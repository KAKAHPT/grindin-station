# frozen_string_literal: true

module Standings
  # The participants' ids in the order of the public standings (Feeds::Standings.ranked), for the viewer's own
  # "#place" line on every page of an event. Ranking reads the whole field, so the order is kept until something
  # that moves it changes: a round closed or undone, a closed round's result, a player, the event. Reports in the
  # round being played move nothing.
  class Places
    KEPT = 5.minutes

    def self.call(event, cache: Rails.cache)
      cache.fetch(["standings/places", event.id, *stamp(event)], expires_in: KEPT) do
        Feeds::Standings.ranked(event).map(&:id)
      end
    end

    def self.stamp(event)
      rounds = Round.where(event_id: event.id)
      rows = [Event.where(id: event.id), EventParticipant.where(event_id: event.id), rounds,
              Result.where(round_id: rounds.finished.select(:id))]
      [event.state, *rows.flat_map { |changed| mark(changed) }]
    end
    private_class_method :stamp

    # [how many rows, the latest change to one of them].
    def self.mark(rows)
      count, latest = rows.pick(Arel.star.count, rows.arel_table[:updated_at].maximum)
      [count, latest&.utc&.iso8601(6)]
    end
    private_class_method :mark
  end
end
