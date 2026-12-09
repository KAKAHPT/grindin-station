# frozen_string_literal: true

module Decklists
  # Deploy day of Moxfield decks (2026-12-09), once: every enrolled player with an account in an event not finished
  # (and not draft or canceled) gets one bell notice that their decklist goes public when the event ends, unless they
  # turn it off in their account; a registration with a link but no frozen copy is also asked to confirm its deck
  # (worded live in NotificationsHelper). Nothing is imported on its own. Returns how many notices were sent.
  class Rollout
    DONE_KEY = "decklists.rollout_done"
    # draft 0, finished 5, canceled 6 for both Tournament and League (integer enums).
    SKIPPED_STATES = [0, 5, 6].freeze

    def self.call
      return 0 if SiteSetting.exists?(key: DONE_KEY)

      SiteSetting.transaction do
        rows =
          entries.pluck(:id, "players.user_id").map do |entry_id, user_id|
            { user_id: user_id, kind: "decklist_public", subject_type: "EventParticipant", subject_id: entry_id }
          end
        Notification.insert_all(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
        SiteSetting.set(DONE_KEY, Time.current.iso8601)
        rows.size
      end
    end

    def self.entries
      EventParticipant.enrolled.joins(:player, :event).where.not(players: { user_id: nil })
        .where.not(events: { state: SKIPPED_STATES })
    end
  end
end
