# frozen_string_literal: true

module Euro
  module TicketChanges
    # The Final TO says no, with a reason: the player keeps the ticket.
    class Decline < Step
      FROM = %w[with_final].freeze
      KIND = "declined"
      REASON = true
      NOTICE = "euro_change_declined"

      private

      def allowed? = by.final?
      def apply = move("declined", decided_by: by.user)
    end
  end
end
