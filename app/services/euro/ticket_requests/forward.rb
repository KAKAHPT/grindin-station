# frozen_string_literal: true

module Euro
  module TicketRequests
    # The country TO passes a regional TO's request to the Final TO (the country has no tickets to give).
    class Forward < Step
      FROM = %w[with_country].freeze
      KIND = "forwarded"
      NOTICE = "euro_tickets_asked"

      private

      def allowed? = holder?
      def apply = move("with_final")
    end
  end
end
