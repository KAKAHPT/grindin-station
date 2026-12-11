# frozen_string_literal: true

module Euro
  module Tickets
    # The Final TO approves a given ticket: the player is qualified, listed publicly, and told by bell.
    class Approve < TicketStep
      KIND = "approved"

      private

      def allowed? = ticket.given?

      def apply
        ticket.update!(state: "approved", approved_by: by.user, approved_at: Time.current)
        Notify.create_for([ticket.player.user_id].compact, kind: "euro_ticket_approved", subject: ticket)
      end
    end
  end
end
