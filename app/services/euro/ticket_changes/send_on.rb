# frozen_string_literal: true

module Euro
  module TicketChanges
    # The country TO passes a regional TO's request on to the Final TO.
    class SendOn < Step
      FROM = %w[with_country].freeze
      KIND = "sent_on"
      NOTICE = "euro_change_waiting"

      private

      def allowed? = holder?
      def apply = move("with_final")
    end
  end
end
