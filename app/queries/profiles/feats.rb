# frozen_string_literal: true

module Profiles
  # The profile's feats (owner, 2026-12-16): small hexagon stickers under Events per month, worked out from the
  # player's finished events of one kind (History rows, any order). Career long: the year and season filters do not
  # change them. Reached feats come in ORDER, then the next milestones still to reach (locked, with what is left).
  # Profile only, never a notification.
  class Feats
    Feat =
      Data.define(:key, :count, :left, :tone, :icon) do
        def locked? = !left.nil?

        # The small number on the sticker's corner; a field size or an Elo is too long for it.
        def badge? = NO_BADGE.exclude?(key)
      end

    # key => [tone, icon]; the tones are the medals' metals (gold, silver, bronze) or white for playing a lot.
    KINDS = {
      cut_streak: %w[gold flame], month_streak: %w[white cal], wins: %w[gold trophy], table_streak: %w[silver bolt],
      seat_four_wins: %w[gold seat], big_cut: %w[bronze crowd], clean_swiss: %w[bronze shield], peak_elo: %w[silver up],
      commanders: %w[white cards], events: %w[white flag], events_next: %w[white flag], wins_next: %w[gold trophy]
    }.freeze
    ORDER = KINDS.keys.freeze
    ICONS = KINDS.values.map(&:last).uniq.freeze
    NO_BADGE = %i[big_cut peak_elo].freeze
    WIN_MILESTONES = [1, 3, 5, 10, 25, 50, 100].freeze
    EVENT_MILESTONES = [10, 25, 50, 100, 200, 500].freeze
    MIN_CUT_STREAK = 2
    MIN_MONTH_STREAK = 3
    MIN_TABLE_STREAK = 3
    MIN_COMMANDERS = 3

    def self.call(rows, peak_elo: nil) = new(rows, peak_elo).call

    def initialize(rows, peak_elo)
      @rows = rows.sort_by { |row| row.event.start_time.to_i }
      @peak_elo = peak_elo
    end

    def call
      return [] if @rows.empty?

      ORDER.filter_map do |key|
        count, left = send(key)
        Feat.new(key: key, count: count, left: left, tone: KINDS[key].first, icon: KINDS[key].last) if count
      end
    end

    private

    def cut_streak = at_least(longest_run(@rows.map(&:made_cut)), MIN_CUT_STREAK)
    def month_streak = at_least(longest_month_run, MIN_MONTH_STREAK)
    def wins = last_reached(WIN_MILESTONES, win_count)
    def table_streak = at_least(longest_run(played_games.map { |_, result| result == :win }), MIN_TABLE_STREAK)
    def seat_four_wins = at_least(swiss_games.count([4, :win]), 1)
    def big_cut = @rows.select(&:made_cut).filter_map(&:participants).max
    def clean_swiss = at_least(@rows.count { |row| clean_swiss?(row) }, 1)
    def peak_elo = @peak_elo&.round
    def commanders = at_least(@rows.filter_map(&:commander).uniq.size, MIN_COMMANDERS)
    def events = last_reached(EVENT_MILESTONES, @rows.size)
    def events_next = next_of(EVENT_MILESTONES, @rows.size)
    def wins_next = next_of(WIN_MILESTONES, win_count)

    def last_reached(milestones, value) = milestones.rfind { |milestone| milestone <= value }

    def next_of(milestones, value)
      milestone = milestones.find { |step| step > value }
      [milestone, milestone - value] if milestone
    end

    def at_least(count, minimum) = (count if count >= minimum)

    def win_count = @win_count ||= @rows.count { |row| row.position == 1 }

    # Every swiss game in play order: the events oldest first, each event's rounds in order.
    def swiss_games = @swiss_games ||= @rows.flat_map { |row| row.swiss_games || [] }

    # The swiss games without the byes: a bye neither extends nor breaks a run of tables won.
    def played_games = swiss_games.reject { |_, result| result == :bye }

    def clean_swiss?(row)
      results = (row.swiss_games || []).map(&:last)
      results.any? { |result| result != :bye } && results.exclude?(:loss)
    end

    def longest_run(flags)
      flags.chunk_while { |a, b| a == b }.select(&:first).map(&:size).max || 0
    end

    # The longest run of calendar months, one after the other, with at least one event.
    def longest_month_run
      months = @rows.map { |row| row.event.start_time.in_time_zone.then { |time| (time.year * 12) + time.month } }.uniq
      months.slice_when { |a, b| b != a + 1 }.map(&:size).max
    end
  end
end
