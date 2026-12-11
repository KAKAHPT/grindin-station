# frozen_string_literal: true

module Euro
  module TicketRequests
    # Whoever holds a request says no, with a reason.
    class Decline < Step
      FROM = Climbing::OPEN
      KIND = "declined"
      REASON = true
      NOTICE = "euro_tickets_declined"

      private

      def allowed? = holder?
      def needs_tournament? = false
      def apply = move("declined", decided_by: by.user)
    end
  end
end
