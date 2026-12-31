# frozen_string_literal: true

module Organizers
  class Community
    # The Statistics tab. Everything counts players, each once, but the months (once a month) and when they register
    # (their entries).
    class Statistics
      Month = Data.define(:first_day, :players, :first_time)
      Elo = Data.define(:under, :middle, :over, :average)

      SPANS = [6, 12, 24].freeze
      MIDDLE = 1500..1600
      HIGHEST = 3
      # How long before the start: at least this for each, the last day being the rest.
      REGISTERED = { earlier: 4.weeks + 1, weeks: 1.week, week: 1.day }.transform_values(&:to_i).freeze
      # The staff made the entry, without the e-mail or with it.
      ADDED = Arel.sql("event_participants.added_by_organizer OR event_participants.added_by_email")

      def initialize(community)
        @community = community
      end

      delegate :countries, to: :@community

      # The last `span` months up to this one (or the next, where a tournament's new month started first).
      def months(span)
        last = [Date.current, *@community.tournaments.first(1).map { |event| Played.day_of(event) }].max
        last = last.beginning_of_month
        span = SPANS.first unless SPANS.include?(span)
        (0...span).reverse_each.map { |back| month(last << back) }
      end

      # { first: 83, returning: 52, regular: 18, away: 31 }
      def regularity
        counts = members.map(&:regularity).tally
        REGULARITIES.index_with { |group| counts.fetch(group, 0) }
      end

      # nil while nobody is rated.
      def elo
        ratings = members.filter_map(&:elo)
        return if ratings.empty?

        under, rest = ratings.partition { |rating| rating < MIDDLE.first }
        middle, over = rest.partition { |rating| MIDDLE.cover?(rating) }
        Elo.new(under: under.size, middle: middle.size, over: over.size, average: @community.average_elo)
      end

      def highest = members.select(&:elo).sort_by { |member| [-member.elo, member.name.downcase] }.first(HIGHEST)

      # { earlier:, weeks:, week:, day: } entries: more than four weeks before the start, one to four, the last week and
      # the last day. Those the staff added are left out.
      def registration
        @registration ||=
          begin
            counts = entries.reject(&:added).map { |entry| lead(entry) }.tally
            [*REGISTERED.keys, :day].index_with { |group| counts.fetch(group, 0) }
          end
      end

      private

      Entry = Data.define(:player_id, :event_id, :registered_at, :added)
      private_constant :Entry

      def members = @community.members

      # { event id => when it was played }, each read once: thousands of entries ask for it.
      def starts = @starts ||= @community.tournaments.to_h { |event| [event.id, event.played_at] }

      # The members' entries.
      def entries
        @entries ||=
          @community.entries.pluck(:player_id, :event_id, :created_at, ADDED)
            .map { |row| Entry.new(*row) }.select { |entry| @community.member(entry.player_id) }
      end

      def month(first_day)
        players = players_by_month.fetch(first_day, [])
        first_time = players.count { |id| @community.member(id).first_on.beginning_of_month == first_day }
        Month.new(first_day: first_day, players: players.size, first_time: first_time)
      end

      # { first day of the month => ids of who played in it }
      def players_by_month
        @players_by_month ||=
          begin
            months = @community.tournaments.to_h { |event| [event.id, Played.day_of(event).beginning_of_month] }
            entries.group_by { |entry| months.fetch(entry.event_id) }
              .transform_values { |rows| rows.map(&:player_id).uniq }
          end
      end

      def lead(entry)
        before = starts.fetch(entry.event_id) - entry.registered_at
        REGISTERED.find { |_group, least| before >= least }&.first || :day
      end
    end
  end
end
