# frozen_string_literal: true

module Euro
  # What the steps of the approval chain share.
  module Chain
    extend self

    # The accounts a waiting request waits for: the country TO above, or every Final TO (the site admins while
    # there is none).
    def holders(entry)
      return [entry.role.parent&.user_id].compact if entry.with_country?

      final_holders
    end

    # Every Final TO (the site admins while there is none).
    def final_holders = Role.active.final_tos.pluck(:user_id).presence || User.where(admin: true).ids

    # The TO acting is the one who organizes this circuit event.
    def own?(by, entry) = by.role.present? && by.role.id == entry.role_id

    # Who gives, closes and asks changes for an event: its own TO, or the Final TO once that TO's role has ended.
    def acts_for?(by, entry) = own?(by, entry) || (by.final? && !entry.role.active?)

    # The players of a circuit event's final standings.
    def placed(entry) = entry.event.event_participants.where.not(final_position: nil)

    # The player who takes over a ticket: another player of the same final standings who holds no ticket.
    def replacement!(ticket, participant_id)
      participant = ticket.event && placed(ticket.euro_event).find_by(id: participant_id)
      raise Refused, :not_a_player if participant.nil? || participant.player_id == ticket.player_id
      raise Refused, :already_qualified if Ticket.live.exists?(player_id: participant.player_id)

      participant
    end

    def audit_ticket(kind, by, ticket)
      Audit.record("euro_ticket_#{kind}", actor: by.user, subject: ticket, event: ticket.event,
                                          player_id: ticket.player_id)
    end

    # Refused, with the number that is missing, when a TO has no room for that many tickets.
    def fit!(role, tickets)
      missing = tickets - Ledger.new.room(role)
      raise Refused.new(:no_room, missing) if missing.positive?
    end

    # Only a visible pod tournament of the TO's own organizer account, and never of a suspended one.
    def submittable?(event, role)
      event.is_a?(::Tournament) && event.event_organizer_id == role.event_organizer_id &&
        event.format == "multiplayer" && ::Event::HIDDEN_STATES.exclude?(event.state) &&
        !role.event_organizer&.suspended?
    end
  end
end
