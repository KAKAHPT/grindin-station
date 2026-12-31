# frozen_string_literal: true

module Pods
  # Extra time for one table, whoever gives it (+5 min, typed minutes, a deck check): added in turn, so two people's
  # +5 are ten minutes, and shown on the Judge Center and on a league's page. The table's own pages follow the row.
  class ExtraTime
    MAX = 60

    # The whole number typed, from 1 to MAX, else nil.
    def self.minutes(typed)
      minutes = Integer(typed.to_s, 10, exception: false)
      minutes if minutes&.between?(1, MAX)
    end

    # Negative minutes take time back, never below zero.
    def self.give(pod, minutes)
      pod.with_lock { pod.update!(extra_time: [pod.extra_time + minutes, 0].max) }
      event = pod.round.event
      ActiveRecord.after_all_transactions_commit do
        LiveBroadcasts.refresh_judge_center(event.id)
        # A league table's players see their extra time on the league page.
        Turbo::StreamsChannel.broadcast_refresh_later_to(event, :tables) if event.is_a?(League)
      end
    end
  end
end
