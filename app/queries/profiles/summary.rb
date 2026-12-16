# frozen_string_literal: true

module Profiles
  # Profile totals from Profiles::History rows: events, top cuts, wins (1st place), top 4 (2nd to 4th: a win is
  # its own award, never also a top 4), other cuts (cuts
  # outside the top 4, so a win or a top 4 is not counted again in the achievements), win rate
  # (wins over games), the record (games won, lost and drawn), conversion rate (cuts over events) in whole
  # percents (nil without a denominator),
  # the six most played commanders as [[name, count], ...] and their win rates as { name => whole percent or nil }
  # (games won over games played in the events with that commander, nil without a game).
  class Summary
    Result = Data.define(:events, :top_cuts, :record, :win_rate, :conversion_rate, :wins, :top4, :other_cuts,
                         :commanders, :commander_win_rates)

    COMMANDERS = 6

    def self.call(rows) = new(rows).call

    def initialize(rows)
      @rows = rows
    end

    def call
      top_cuts = @rows.count(&:made_cut)
      Result.new(events: @rows.size, top_cuts: top_cuts, record: %i[wins losses draws].map { |key| @rows.sum(&key) },
                 win_rate: percent(@rows.sum(&:wins), @rows.sum(&:games)),
                 conversion_rate: percent(top_cuts, @rows.size),
                 **placings, commanders: commanders, commander_win_rates: commander_win_rates(commanders))
    end

    private

    def placings
      { wins: @rows.count { |row| row.position == 1 },
        top4: @rows.count { |row| row.position&.between?(2, 4) },
        other_cuts: @rows.count { |row| row.made_cut && !row.position&.between?(1, 4) } }
    end

    def percent(part, whole)
      (part * 100.0 / whole).round unless whole.zero?
    end

    def commanders
      @rows.filter_map(&:commander).tally.sort_by { |name, count| [-count, name] }.first(COMMANDERS)
    end

    def commander_win_rates(top)
      top.to_h do |name, _count|
        rows = @rows.select { |row| row.commander == name }
        [name, percent(rows.sum(&:wins), rows.sum(&:games))]
      end
    end
  end
end
