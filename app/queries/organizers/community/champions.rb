# frozen_string_literal: true

module Organizers
  class Community
    # Who won these tournaments: most wins first, then the newest win. member is nil for a winner without an account
    # (one row for each tournament, since nobody knows whether two names are one person) or with a removed one: they
    # are named and cannot be chosen.
    class Champions
      Row =
        Data.define(:name, :member, :events, :last_on) do
          def wins = events.size
        end

      def initialize(community)
        @community = community
      end

      delegate :size, to: :rows

      def rows
        @rows ||=
          winners.group_by(&:player_id).map { |player_id, entries| row(player_id, entries) }
            .sort_by { |row| [-row.wins, -row.last_on.jd, row.name.downcase] }
      end

      private

      def winners = @community.entries.where(final_position: 1).includes(player: :user).to_a

      def row(player_id, entries)
        won = entries.to_set(&:event_id)
        events = @community.tournaments.select { |event| won.include?(event.id) }
        Row.new(name: entries.first.player.name, member: @community.member(player_id), events: events,
                last_on: events.first.start_time.to_date)
      end
    end
  end
end
