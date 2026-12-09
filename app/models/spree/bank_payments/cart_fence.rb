module Spree
  module BankPayments
    # Keeps a bank transfer session from fencing its cart, until money arrives.
    #
    # From Spree 6.0.7 a cart is locked (Store API writes answer 409
    # completion_in_progress) once one of its payment sessions is processing
    # or completed, or a payment settled from one is past checkout: Spree reads
    # that as the gateway having taken the buyer's money, which the cart's
    # contents must then match. A bank transfer session is processing from the
    # moment the buyer completes it, and its payment pending, yet no money has
    # moved: it moves only when a transfer is applied, after the order is
    # placed. Fenced, a buyer whose order then failed to place could neither
    # change the cart nor choose another method, and ReleaseSelection would
    # leave the bank transfer, and its discount, in place.
    #
    # So the fence is decided as Spree decides it, over the cart's sessions
    # less its bank transfer sessions that no completed payment settled. Any
    # other gateway's session fences exactly as before, and so does a bank
    # transfer one whose payment is completed. A completion attempt still
    # claims the cart through completion_attempt_claimed?, which this leaves
    # alone.
    #
    # Prepended onto Spree::Cart only where Spree defines
    # payment_session_settled? (6.0.7 and later). The method body follows
    # Spree's: check it against each Spree release (see the version guard in
    # spec/models/spree/bank_payments/cart_fence_spec.rb).
    module CartFence
      def payment_session_settled?
        return false unless persisted?
        return super unless unpaid_bank_transfer_sessions.exists?

        sessions = payment_sessions.where.not(id: unpaid_bank_transfer_sessions.select(:id))
        accepted = sessions.where(status: %w[processing completed])
        voided = payments.where(status: Spree::Payment::INVALID_STATUSES).where(session_payment_match)
        live = payments.valid.where(session_payment_match)

        accepted.where.not(voided.arel.exists).exists? ||
          accepted.where(live.arel.exists).exists? ||
          payments.valid.where.not(status: 'checkout').where(sessions.where(session_payment_match).arel.exists).exists?
      end

      private

      # This cart's bank transfer sessions no completed payment settled.
      def unpaid_bank_transfer_sessions
        paid = payments.where(status: 'completed').where(session_payment_match)

        payment_sessions.where(type: Spree::PaymentSessions::BankTransfer.sti_name).where.not(paid.arel.exists)
      end
    end
  end
end
