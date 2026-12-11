# frozen_string_literal: true

module Euro
  module Events
    # The submitter answers a request that was sent back: it walks the chain again from the start.
    class Resubmit < Step
      FROM = %w[sent_back].freeze
      KIND = "resubmitted"
      NOTICE = "euro_event_waiting"

      private

      def allowed? = submitter?

      # Sending again is submitting: it follows the TOs' switch.
      def check
        raise Refused, :switched_off unless by.site_admin? || Permissions.on?(:tos_submit_events)

        super
      end

      def apply
        tickets = @tickets || entry.tickets_asked
        move(entry.role.regional_to? ? "with_country" : "with_final", tickets: tickets, tickets_asked: tickets)
      end
    end
  end
end
