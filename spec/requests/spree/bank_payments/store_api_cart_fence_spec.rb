require 'spec_helper'

# The buyer completed bank transfer, but the order was not placed (a line
# went out of stock, a coupon lapsed). The storefront tells them to try
# again, so the cart must still take changes and another choice of method.
# Spree 6.0.7 would lock it with 409 completion_in_progress: see CartFence.
RSpec.describe 'Bank transfer chosen, order not placed, through the Store API', type: :request do
  let(:gateway) { create(:bank_transfer_gateway) }
  let(:cart) { bank_transfer_cart(gateway: gateway, price: 100) }
  let(:api_key) { create(:api_key, :publishable, store: cart.store) }
  let(:headers) { { 'x-spree-api-key' => api_key.token, 'x-spree-token' => cart.token } }
  let(:base) { "/api/v3/store/carts/#{cart.prefixed_id}" }
  let!(:bank_session) do
    post "#{base}/payment_sessions", params: { payment_method_id: gateway.prefixed_id }, headers: headers, as: :json
    session = JSON.parse(response.body)
    patch "#{base}/payment_sessions/#{session['id']}/complete", params: {}, headers: headers, as: :json
    Spree::PaymentSessions::BankTransfer.find_by_prefix_id!(session['id'])
  end

  def json_response
    JSON.parse(response.body)
  end

  it 'takes another line' do
    post "#{base}/items", params: { variant_id: create(:variant).prefixed_id, quantity: 1 }, headers: headers, as: :json

    expect(response).to have_http_status(:created).or have_http_status(:ok)
  end

  it 'changes the quantity of a line' do
    item = cart.line_items.first
    patch "#{base}/items/#{item.prefixed_id}", params: { quantity: item.quantity + 1 }, headers: headers, as: :json

    expect(response).to have_http_status(:ok)
  end

  context 'when the buyer chooses another session method' do
    let(:other) { create(:bogus_payment_method, store: cart.store) }

    before do
      post "#{base}/payment_sessions", params: { payment_method_id: other.prefixed_id }, headers: headers, as: :json
    end

    it 'creates its session' do
      expect(response).to have_http_status(:created)
    end

    it 'releases bank transfer: voids its payment and cancels its session' do
      expect(bank_session.reload).to have_attributes(status: 'canceled')
      expect(bank_session.reload_payment).to have_attributes(status: 'void')
    end

    it 'sizes the new session without the bank transfer discount' do
      expect(json_response['amount'].to_d).to eq(cart.reload.total)
      expect(cart.total).to eq(100)
    end
  end

  context 'when the buyer chooses bank transfer again' do
    before do
      post "#{base}/payment_sessions", params: { payment_method_id: gateway.prefixed_id }, headers: headers, as: :json
    end

    it 'creates a fresh session and cancels the old one' do
      expect(response).to have_http_status(:created)
      expect(json_response['id']).not_to eq(bank_session.prefixed_id)
      expect(bank_session.reload).to have_attributes(status: 'canceled')
    end
  end

  # Spree 6.1 returns the payment of a cart that no retry can complete. A bank
  # transfer took none, so the buyer gets the failure itself and keeps the
  # session to complete once the cart is fixed.
  context 'when completing fails for a reason only a change to the cart fixes' do
    before do
      cart.update_columns(email: nil)
      post "#{base}/complete", headers: headers, as: :json
    end

    it 'answers with the failure, not a returned payment' do
      expect(response).to have_http_status(:unprocessable_content)
      expect(json_response.dig('error', 'code')).not_to eq('payment_returned')
    end

    it 'leaves the bank transfer session and its payment as they were' do
      expect(bank_session.reload).to have_attributes(status: 'processing')
      expect(bank_session.reload_payment).to have_attributes(status: 'pending')
    end
  end

  it 'places the order when the buyer tries again' do
    patch "#{base}/payment_sessions/#{bank_session.prefixed_id}/complete", params: {}, headers: headers, as: :json
    post "#{base}/complete", headers: headers, as: :json

    expect(response).to have_http_status(:created).or have_http_status(:ok)
    expect(cart.reload.completed_at).to be_present
  end
end
