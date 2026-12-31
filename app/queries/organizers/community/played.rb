# frozen_string_literal: true

module Organizers
  class Community
    # When a finished tournament was played: its start, except where that cannot be true, a date to be announced (its
    # dates are only an estimate) or one still to come. Then it is when its first round started, or without any, the
    # last change to it at the latest.
    module Played
      extend self

      # In SQL, over events.
      def at
        Arel.sql(Tournament.sanitize_sql([<<~SQL.squish, { now: Time.current }]))
          CASE WHEN events.date_tba OR events.start_time > :now
            THEN COALESCE((SELECT MIN(rounds.started_at) FROM rounds WHERE rounds.event_id = events.id),
                          LEAST(events.start_time, events.updated_at))
            ELSE events.start_time END
        SQL
      end

      # The day where the event is, of one of Community#tournaments.
      def day_of(event) = event.played_at.in_time_zone(event.local_zone).to_date
    end
  end
end
