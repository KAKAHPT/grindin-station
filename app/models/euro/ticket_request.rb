# frozen_string_literal: true

module Euro
  # A TO asks for more tickets for one accepted event, with a reason. A regional TO's request waits for their
  # country TO (who gives from the country's free tickets, forwards or declines), a country TO's for the Final TO.
  class TicketRequest < ApplicationRecord
    include Climbing

    STATES = %w[with_country with_final granted declined withdrawn].freeze

    belongs_to :euro_event, class_name: "Euro::Event"

    validates :amount, :amount_asked, numericality: { only_integer: true, greater_than: 0 }

    delegate :event, to: :euro_event
  end
end
