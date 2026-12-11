# frozen_string_literal: true

module Euro
  # What the steps of the approval chain share.
  module Chain
    extend self

    # The accounts a waiting request waits for: the country TO above, or every Final TO (the site admins while
    # there is none).
    def holders(entry)
      return [entry.role.parent&.user_id].compact if entry.with_country?

      Role.active.final_tos.pluck(:user_id).presence || User.where(admin: true).ids
    end

    # Refused, with the number that is missing, when a TO has no room for that many tickets.
    def fit!(role, tickets)
      missing = tickets - Ledger.new.room(role)
      raise Refused.new(:no_room, missing) if missing.positive?
    end

    # Only a visible pod tournament of the TO's own organizer account.
    def submittable?(event, role)
      event.is_a?(::Tournament) && event.event_organizer_id == role.event_organizer_id &&
        event.format == "multiplayer" && ::Event::HIDDEN_STATES.exclude?(event.state)
    end
  end
end
