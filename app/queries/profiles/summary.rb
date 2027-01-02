# frozen_string_literal: true

module Profiles
  # Profile totals from Profiles::History rows: events, top cuts, wins (1st place), marks (each event once, for the
  # best thing done in it: History::Row#mark), top 4 (2nd to 4th, for cedhpt.com), win rate (wins over games), the
  # record (games won, lost and drawn), conversion rate (cuts over events) in whole percents (nil without a denominator),
  # the six most played commanders as [[name, count], ...] and their win rates as { name => whole percent or nil }
  # (games won over games played in the events with that commander, nil without a game). A pair written in either order
  # is one commander, named as in the newest event.
  class Summary
    Result = Data.define(:events, :top_cuts, :record, :win_rate, :conversion_rate, :wins, :marks, :top4,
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
                 **placings, commanders: commanders, commander_win_rates: commander_win_rates)
    end

    private

    def placings
      { wins: @rows.count { |row| row.position == 1 },
        marks: { wins: 0, finals: 0, cuts: 0 }.merge(@rows.filter_map(&:mark).tally),
        top4: @rows.count { |row| row.position&.between?(2, 4) } }
    end

    def percent(part, whole)
      (part * 100.0 / whole).round unless whole.zero?
    end

    # [[name, its rows], ...], the most played first.
    def top_commanders
      @top_commanders ||= @rows.select(&:commander).group_by(&:pair).values.map { |rows| [rows.first.commander, rows] }
        .sort_by { |name, rows| [-rows.size, name] }.first(COMMANDERS)
    end

    def commanders = top_commanders.map { |name, rows| [name, rows.size] }

    def commander_win_rates
      top_commanders.to_h { |name, rows| [name, percent(rows.sum(&:wins), rows.sum(&:games))] }
    end
  end
end
