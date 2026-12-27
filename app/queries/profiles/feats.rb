# frozen_string_literal: true

module Profiles
  # The profile's feats (plain sentences since 2026-12-27), worked out from the player's finished events of one kind
  # (History rows, any order). Career long: the year does not change them. Only what the page does not say elsewhere:
  # wins, events and commanders have their own place. Profile only, never a notification.
  class Feats
    Feat = Data.define(:key, :count)
    ORDER = %i[cut_streak month_streak table_streak seat_four_wins big_cut clean_swiss peak_elo].freeze
    MIN_CUT_STREAK = 2
    MIN_MONTH_STREAK = 3
    MIN_TABLE_STREAK = 3

    def self.call(rows, peak_elo: nil) = new(rows, peak_elo).call

    def initialize(rows, peak_elo)
      @rows = rows.sort_by { |row| row.event.start_time.to_i }
      @peak_elo = peak_elo
    end

    def call
      return [] if @rows.empty?

      ORDER.filter_map { |key| send(key)&.then { |count| Feat.new(key: key, count: count) } }
    end

    private

    def cut_streak = at_least(longest_run(@rows.map(&:made_cut)), MIN_CUT_STREAK)
    def month_streak = at_least(longest_month_run, MIN_MONTH_STREAK)
    def table_streak = at_least(longest_run(played_games.map { |_, result| result == :win }), MIN_TABLE_STREAK)
    def seat_four_wins = at_least(swiss_games.count([4, :win]), 1)
    def big_cut = @rows.select(&:made_cut).filter_map(&:participants).max
    def clean_swiss = at_least(@rows.count { |row| clean_swiss?(row) }, 1)
    def peak_elo = @peak_elo&.round

    def at_least(count, minimum) = (count if count >= minimum)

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
      months = @rows.map { |row| row.event.start_time.then { |time| (time.year * 12) + time.month } }.uniq
      months.slice_when { |a, b| b != a + 1 }.map(&:size).max
    end
  end
end
