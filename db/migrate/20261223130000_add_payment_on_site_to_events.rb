# frozen_string_literal: true

# The entry fee is paid at the venue: the event says "Payment on site" instead of a price or "Free entry".
class AddPaymentOnSiteToEvents < ActiveRecord::Migration[8.1]
  def change = add_column(:events, :payment_on_site, :boolean, null: false, default: false)
end
