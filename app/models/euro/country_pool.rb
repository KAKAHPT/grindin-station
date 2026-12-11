# frozen_string_literal: true

module Euro
  # The tickets the Final TO gave one country. Its country TO shares them with their own events and their regional
  # TOs (Euro::Ledger does the sums; Euro::Tickets::SetPool is the only writer).
  class CountryPool < ApplicationRecord
    validates :country, format: { with: /\A[A-Z]{2}\z/ }, uniqueness: true
    validates :tickets, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
  end
end
