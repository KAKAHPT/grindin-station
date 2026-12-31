# frozen_string_literal: true

module Organizers
  class Community
    # The members of these tournaments, read and added up by the database in one question.
    class Members
      # The day where the event is, as start_time.to_date in Ruby.
      DAY = "(events.start_time AT TIME ZONE 'UTC' AT TIME ZONE events.time_zone)::date"
      ENTRIES = <<~SQL.squish
        event_participants.player_id, event_participants.event_id, event_participants.final_position, events.start_time,
        #{DAY} AS day, COUNT(*) OVER (PARTITION BY event_participants.event_id) AS field
      SQL
      # The lowest place, then the bigger field, then the newer.
      BEST = <<~SQL.squish
        ORDER BY entries.final_position, entries.field DESC, entries.start_time DESC, entries.event_id)
          FILTER (WHERE entries.final_position IS NOT NULL))[1]
      SQL
      ELO = <<~SQL.squish
        LEFT JOIN elo_ratings ON elo_ratings.player_id = players.id AND elo_ratings.season IS NULL
          AND elo_ratings.play = 'multiplayer'
      SQL
      COLUMNS = {
        player_id: "players.id", user_id: "users.id", name: "users.name", handle: "users.handle",
        visibility: "users.visibility", country: "users.country", elo: "elo_ratings.rating", tournaments: "COUNT(*)",
        first_on: "MIN(entries.day)", last_on: "MAX(entries.day)", position: "MIN(entries.final_position)",
        field: "(ARRAY_AGG(entries.field #{BEST}", best_event: "(ARRAY_AGG(entries.event_id #{BEST}"
      }.transform_values { |column| Arel.sql(column) }.freeze

      def initialize(tournaments, visibility)
        @events = tournaments.index_by(&:id)
        @visibility = visibility
      end

      def to_a
        return [] if @events.empty?

        Player.with(entries: entries).joins("INNER JOIN entries ON entries.player_id = players.id").joins(:user)
          .joins(ELO).where(users: { anonymized_at: nil }).group("players.id, users.id, elo_ratings.id")
          .pluck(*COLUMNS.values).map { |row| member(COLUMNS.keys.zip(row).to_h) }
      end

      private

      def entries = EventParticipant.counted.where(event_id: @events.keys).joins(:event).select(ENTRIES)

      def member(row)
        visible = @visibility.shown?(row[:user_id], row.delete(:visibility))
        row.merge!(handle: nil, country: nil, elo: nil) unless visible
        Member.new(**row, visible: visible, elo: row[:elo]&.round, best_event: @events[row[:best_event]])
      end
    end
  end
end
