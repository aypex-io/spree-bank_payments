# Workflow hooks register once, at the top level: Spree's hook registry is
# never reset, and stores handler class names, which resolve fresh on each
# call so they survive code reloads.
Spree.hooks.register('carts.complete.validate', 'Spree::BankPayments::SettleAtCompletion')
Spree.hooks.register('payments.capture.validate', 'Spree::BankPayments::GuardCapture')

# Staff roles grant read_bank_payments (the queue, suggestions, health) and
# write_bank_payments (recording, applying, ignoring, accounts). Resolved
# lazily, so the classes need not be loaded yet.
unless Spree.permissions.scope(:bank_payments)
  Spree.permissions.register_scope(:bank_payments, group: :orders, resources: lambda {
    [Spree::BankPayments::IncomingTransfer, Spree::BankPayments::BankAccount]
  })
end

Rails.application.config.after_initialize do
  Rails.application.config.spree.payment_methods << Spree::BankPayments::Gateway

  # Here rather than only in `to_prepare`: spree_core assigns
  # `config.spree.adjusters` in its own after_initialize, which runs before
  # this one and would wipe an earlier registration.
  Spree::BankPayments.register_discount_adjuster!

  # Through Spree.subscribers, never Spree::Events.subscribe: activate!
  # does nothing once the registry holds any subscription, so a block
  # subscribed before Spree activates would leave every one of Spree's own
  # subscribers unregistered. Spree activates this list after every engine's
  # after_initialize and again after each code reload. Names, not classes,
  # so Spree resolves the reloaded constant.
  Spree::BankPayments.register_api_fields!

  %w[
    Spree::BankPayments::OrderPlacedSubscriber
    Spree::BankPayments::InstructionsMailerSubscriber
  ].each do |subscriber|
    Spree.subscribers << subscriber unless Spree.subscribers.include?(subscriber)
  end
end

# Registrations that must be repeated after every code reload, because
# Zeitwerk re-creates the classes they hold (and the reconciler registry, a
# class-instance variable). `after_initialize` runs once at boot; `to_prepare`
# runs then and on every reload. Each call here is idempotent.
#
# The payment-method line above stays in `after_initialize`:
# `config.spree.payment_methods` is a plain Array, so running that line on
# every reload would duplicate the entry.
Rails.application.config.to_prepare do
  Spree::BankPayments::Reconcilers::Base.register('manual', Spree::BankPayments::Reconcilers::Manual)

  Spree::BankPayments.declare_events!

  # Releases bank transfer before the Store API sizes another method's
  # session or payment. Re-checked per reload: both the controllers and the
  # module autoload.
  [
    Spree::Api::V3::Store::Carts::PaymentSessionsController,
    Spree::Api::V3::Store::Carts::PaymentsController
  ].each do |controller|
    next if controller.ancestors.include?(Spree::BankPayments::ReleaseOnOtherMethod)

    controller.prepend(Spree::BankPayments::ReleaseOnOtherMethod)
  end

  # Spree 6.0.7 fences a cart once a payment session on it has taken money;
  # a bank transfer session takes none until a transfer is applied.
  if Spree::Cart.method_defined?(:payment_session_settled?) &&
     !Spree::Cart.ancestors.include?(Spree::BankPayments::CartFence)
    Spree::Cart.prepend(Spree::BankPayments::CartFence)
  end

  # Spree 6.1 returns the payment of a cart's sessions holding money when its
  # completion is blocked; an unpaid bank transfer session holds none.
  if Spree::Cart.method_defined?(:payment_sessions_holding_money) &&
     Spree::Cart.ancestors.include?(Spree::BankPayments::CartFence) &&
     !Spree::Cart.ancestors.include?(Spree::BankPayments::UnpaidSessionsHoldNoMoney)
    Spree::Cart.prepend(Spree::BankPayments::UnpaidSessionsHoldNoMoney)
  end

  # Swaps in the freshly autoloaded adjuster after a code reload. A no-op on
  # first boot, before core has seeded the array.
  Spree::BankPayments.register_discount_adjuster!
end
