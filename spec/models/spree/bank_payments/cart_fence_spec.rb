require 'spec_helper'

# Spree 6.0.7 fences a cart once a payment session on it has taken money. A
# bank transfer session takes none until a transfer is applied, so it must
# not fence the cart; every other session must fence it as Spree decides.
RSpec.describe Spree::BankPayments::CartFence do
  before do
    skip 'Spree fences carts by payment session from 6.0.7' unless Spree::Cart.method_defined?(:payment_session_settled?)
  end

  let(:gateway) { create(:bank_transfer_gateway) }
  let(:cart) { bank_transfer_cart(gateway: gateway, price: 100) }

  def complete_bank_transfer
    session = gateway.create_payment_session(order: cart)
    gateway.complete_payment_session(payment_session: session)
    session
  end

  it 'is prepended onto Spree::Cart' do
    expect(Spree::Cart.ancestors).to include(described_class)
  end

  it 'leaves a cart whose bank transfer session the buyer completed open to changes' do
    complete_bank_transfer

    expect(cart.reload.completion_claimed?).to be(false)
  end

  it 'fences the cart once a transfer has paid its bank transfer payment' do
    session = complete_bank_transfer
    session.reload_payment.update_columns(status: 'completed')

    expect(cart.reload.completion_claimed?).to be(true)
  end

  it "fences the cart while another gateway's session has taken money" do
    create(:bogus_payment_session, :processing, cart: cart)

    expect(cart.reload.completion_claimed?).to be(true)
  end

  it "fences the cart while another gateway's session has taken money beside a completed bank transfer" do
    complete_bank_transfer
    create(:bogus_payment_session, :processing, cart: cart)

    expect(cart.reload.completion_claimed?).to be(true)
  end

  it "leaves the cart open beside another gateway's failed session that took nothing" do
    complete_bank_transfer
    create(:bogus_payment_session, :failed, cart: cart)

    expect(cart.reload.completion_claimed?).to be(false)
  end

  it 'still lets a completion attempt claim the cart' do
    complete_bank_transfer
    cart.update_columns(completing_at: Time.current)

    expect(cart.reload.completion_claimed?).to be(true)
  end

  # Spree 6.1 returns the payment of every session holding money when a
  # completion is blocked; an unpaid bank transfer holds none.
  describe '#payment_sessions_holding_money' do
    before do
      skip 'Spree returns blocked payments from 6.1' unless Spree::Cart.include?(Spree::BankPayments::UnpaidSessionsHoldNoMoney)
    end

    it 'is prepended onto Spree::Cart' do
      expect(Spree::Cart.ancestors).to include(Spree::BankPayments::UnpaidSessionsHoldNoMoney)
    end

    it 'leaves out a bank transfer session the buyer completed but nobody paid' do
      complete_bank_transfer

      expect(cart.reload.payment_sessions_holding_money).to be_empty
    end

    it 'lists a bank transfer session once a transfer has paid it' do
      session = complete_bank_transfer
      session.reload_payment.update_columns(status: 'completed')

      expect(cart.reload.payment_sessions_holding_money).to contain_exactly(session)
    end

    it "lists another gateway's session beside an unpaid bank transfer" do
      complete_bank_transfer
      other = create(:bogus_payment_session, :processing, cart: cart)
      create(:payment, order: cart, payment_method: other.payment_method,
                       amount: cart.total, status: 'pending', response_code: other.external_id)

      expect(cart.reload.payment_sessions_holding_money).to contain_exactly(other)
    end
  end

  # CartFence#payment_session_settled? repeats Spree's own body over fewer
  # sessions. Check it against each new Spree release, then add the version.
  it 'has been checked against this Spree release' do
    expect(Spree.version).to be_in(%w[6.0.7 6.1.0 6.1.1]),
                             "Spree #{Spree.version} is not checked. Compare Spree::Cart#payment_session_settled? " \
                             'with Spree::BankPayments::CartFence, update the copy if Spree changed it, then add ' \
                             'the version here.'
  end
end
