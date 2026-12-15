module Spree
  module BankPayments
    # Keeps an unpaid bank transfer session from being "returned" (Spree 6.1).
    #
    # Spree 6.1 returns the payment of every session this method lists when the
    # cart fails to complete for a reason no retry can change (a lapsed
    # coupon, a failed validation): it voids the payment, cancels the
    # session, reports a PaymentReturned error and answers 422
    # payment_returned. Spree lists a session by its pending payment, not
    # through payment_session_settled?, so an unpaid bank transfer session
    # would be "returned" though no money moved, and the buyer told so. Left
    # out, the cart answers with the failure itself, and the buyer can fix
    # the cart and complete with the same session, as on 6.0.7.
    #
    # Prepended onto Spree::Cart, after CartFence (whose
    # unpaid_bank_transfer_sessions it reads), only where Spree defines
    # payment_sessions_holding_money (6.1 and later).
    module UnpaidSessionsHoldNoMoney
      def payment_sessions_holding_money
        unpaid = unpaid_bank_transfer_sessions.ids
        return super if unpaid.empty?

        super.reject { |payment_session| unpaid.include?(payment_session.id) }
      end
    end
  end
end
