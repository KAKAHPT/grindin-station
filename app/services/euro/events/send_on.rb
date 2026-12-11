# frozen_string_literal: true

module Euro
  module Events
    # The country TO sends a regional TO's event on to the Final TO, with the tickets they think right.
    class SendOn < Step
      FROM = %w[with_country].freeze
      KIND = "sent_on"
      NOTICE = "euro_event_waiting"

      private

      def allowed? = holder?
      def apply = move("with_final", tickets: @tickets || entry.tickets)
    end
  end
end
