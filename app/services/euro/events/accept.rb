# frozen_string_literal: true

module Euro
  module Events
    # The Final TO accepts an event: only now are its tickets spent, out of its organizer's share (regional TO) or
    # the rest of the country's pool (country TO). Refused with the missing number when they do not fit.
    class Accept < Step
      FROM = %w[with_final].freeze
      KIND = "accepted"
      NOTICE = "euro_event_accepted"

      private

      def allowed? = by.final?

      def apply
        tickets = @tickets || entry.tickets
        Chain.fit!(entry.role, tickets)
        move("accepted", tickets: tickets, decided_by: by.user)
      end
    end
  end
end
