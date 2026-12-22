# frozen_string_literal: true

module SavedEvents
  # Sends one notice kind to the players who saved the event and are not in it (a waiting-list entry counts as in
  # it, a dropped one does not), once per save: the kind is then kept in the save's notified list.
  module Notify
    KINDS = %w[saved_few_seats saved_date_announced].freeze
    # "Few places" (owner, 2026-12-09): this many places left or fewer, in an event with a player limit.
    FEW_SEATS = 5

    extend self

    def call(event, kind)
      raise ArgumentError, kind unless KINDS.include?(kind)

      waiting(event, kind).map do |save|
        save.update_columns(notified: save.notified + [kind]) # rubocop:disable Rails/SkipsModelValidations
        Notification.create!(user_id: save.user_id, kind: kind, subject: event)
      end
    end

    private

    def waiting(event, kind)
      # Guests have no account: one NULL in the list would leave everyone out (NOT IN).
      inside = event.event_participants.playing.joins(:player).where.not(players: { user_id: nil })
        .select("players.user_id")
      event.saved_events.where.not("? = ANY (notified)", kind).where.not(user_id: inside).to_a
    end
  end
end
