# frozen_string_literal: true

module Euro
  module TicketChanges
    # The Final TO accepts. The old ticket is closed and kept as history. A replacement gets a ticket already
    # approved and not paid (the old ticket's money is settled outside the site); a release takes one ticket out
    # of the event, its organizer's share and the country, so one seat of the Final is free again.
    class Accept < Step
      FROM = %w[with_final].freeze
      KIND = "accepted"
      NOTICE = "euro_change_accepted"

      private

      def allowed? = by.final? && ticket.approved?

      def apply
        fresh = request.replace? ? replace : release
        move("accepted", decided_by: by.user, new_ticket: fresh)
      end

      def replace
        participant = Chain.replacement!(ticket, request.new_participant_id)
        ticket.update!(state: "replaced")
        fresh = approved_ticket(participant)
        Notify.create_for([participant.player.user_id].compact, kind: "euro_ticket_approved", subject: fresh)
        fresh
      end

      def approved_ticket(participant)
        Ticket.create!(euro_event: entry, player_id: participant.player_id, event_participant: participant,
                       state: "approved", given_by: request.role.user, approved_by: by.user,
                       approved_at: Time.current)
      end

      def release
        ticket.update!(state: "released")
        lower(entry)
        lower(request.role) if request.role.regional_to?
        lower(CountryPool.find_by!(country: entry.country))
        nil
      end

      def lower(holder) = holder.update!(tickets: holder.tickets - 1)
    end
  end
end
