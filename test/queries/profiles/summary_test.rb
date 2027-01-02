# frozen_string_literal: true

require "test_helper"

module Profiles
  class SummaryTest < ActiveSupport::TestCase
    test "counts events, cuts, wins and top 4 (a win is not a top 4), with win and conversion rates in percents" do
      rows = [row(position: 1, made_cut: true, wins: 2, losses: 1, draws: 0),
              row(position: 4, made_cut: true, wins: 0, losses: 2, draws: 1),
              row(position: 9, made_cut: false, wins: 0, losses: 1, draws: 1)]

      summary = Summary.call(rows)

      assert_equal [3, 2, 1, 1], [summary.events, summary.top_cuts, summary.wins, summary.top4]
      assert_equal 25, summary.win_rate
      assert_equal 67, summary.conversion_rate
    end

    # The profile's three figures (2026-12-27): a final is a cut that reached the last table, first to fourth in
    # tables of four and the last two in 1v1; a win is a win and no final.
    test "finals: the cuts that ended in the top 4, or in the top 2 of a 1v1" do
      duel = Struct.new(:one_v_one?).new(true)
      rows = [row(position: 1, made_cut: true), row(position: 4, made_cut: true), row(position: 5, made_cut: true),
              row(position: 1, made_cut: false), row(position: nil, made_cut: true),
              row(position: 2, made_cut: true, event: duel), row(position: 3, made_cut: true, event: duel)]

      assert_equal({ wins: 2, finals: 2, cuts: 3 }, Summary.call(rows).marks)
    end

    test "marks: an event gives only the best one, the win over the final and the final over the cut" do
      rows = [row(position: 1, made_cut: true), row(position: 1, made_cut: false), row(position: 2, made_cut: true),
              row(position: 9, made_cut: true), row(position: 12, made_cut: true), row(position: 13, made_cut: true),
              row(position: 2, made_cut: false)]
      summary = Summary.call(rows)

      assert_equal({ wins: 2, finals: 1, cuts: 3 }, summary.marks)
      assert_equal [5, 71], [summary.top_cuts, summary.conversion_rate], "every cut still counts in the conversion"
    end

    test "nil positions count neither as wins nor top 4" do
      summary = Summary.call([row(position: nil)])

      assert_equal [0, 0], [summary.wins, summary.top4]
    end

    test "no rows: zero counts and nil rates" do
      summary = Summary.call([])

      assert_equal [0, 0, 0, 0], [summary.events, summary.top_cuts, summary.wins, summary.top4]
      assert_nil summary.win_rate
      assert_nil summary.conversion_rate
      assert_empty summary.commanders
    end

    test "no games played: nil win rate" do
      assert_nil Summary.call([row(wins: 0, losses: 0, draws: 0)]).win_rate
    end

    test "commanders: top 6 by count, then name A-Z, without nil" do
      names = ["Tymna", "Kinnan", "Kinnan", "Rograkh", "Rograkh", "Blue Farm", "Atraxa", "Sisay", "Tivit", nil, nil]
      rows = names.map { |name| row(commander: name) }

      assert_equal [["Kinnan", 2], ["Rograkh", 2], ["Atraxa", 1], ["Blue Farm", 1], ["Sisay", 1], ["Tivit", 1]],
                   Summary.call(rows).commanders
    end

    # The profile's commanders show each one's win rate (2026-12-16): its games won over its games played.
    test "commander win rates: wins over games of the events played with it, nil without a game" do
      rows = [row(commander: "Kinnan", wins: 2, losses: 1), row(commander: "Kinnan", wins: 0, losses: 3, draws: 1),
              row(commander: "Tymna", wins: 0, losses: 0, draws: 0), row(wins: 5, losses: 0)]

      assert_equal({ "Kinnan" => 29, "Tymna" => nil }, Summary.call(rows).commander_win_rates)
    end

    # Seen on staging, 2026-12-26: Tymna with Kraum and Kraum with Tymna were two commanders.
    test "the same pair written in the other order is one commander, named as in the newest event" do
      rows = [row(commander: "Kraum / Tymna", wins: 2, losses: 0), row(commander: "Tymna / Kraum", wins: 0, losses: 2),
              row(commander: "Kinnan")]
      summary = Summary.call(rows)

      assert_equal [["Kraum / Tymna", 2], ["Kinnan", 1]], summary.commanders
      assert_equal 50, summary.commander_win_rates["Kraum / Tymna"]
    end

    private

    # A History row with 1 win and 1 loss at 5th place unless given.
    def row(**attrs)
      record = { wins: 1, losses: 1, draws: 0 }.merge(attrs.slice(:wins, :losses, :draws))
      History::Row.new(event: nil, position: 5, participants: 16, decklist_visible: false, decklist: nil,
                       made_cut: false, cut_size: nil, commander: nil, organizer_name: "Org", format_line: "cEDH",
                       season: nil, round_seats: nil, kind: "tournament", swiss_games: nil,
                       **record, games: record.values.sum,
                       **attrs.except(*record.keys))
    end
  end
end
