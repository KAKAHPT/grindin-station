# frozen_string_literal: true

require "test_helper"

module Profiles
  # The profile's feats (owner, 2026-12-16): small hexagon stickers under Events per month, worked out from the
  # player's finished events of one kind. Profile only, never a notification.
  class FeatsTest < ActiveSupport::TestCase
    Event = Struct.new(:name, :start_time)

    test "no events: no feats" do
      assert_empty Feats.call([])
    end

    test "top cuts in a row: the longest run of events with a cut, oldest to newest, from two" do
      rows =
        %w[2026-01-10 2026-02-10 2026-03-10 2026-04-10 2026-05-10 2026-06-10].zip([1, 1, 0, 1, 1, 1])
          .map { |day, cut| row(day, made_cut: cut == 1) }

      assert_equal 3, feat(rows.reverse, :cut_streak).count
      assert_nil feat([row("2026-01-10", made_cut: true)], :cut_streak)
    end

    test "months in a row: the longest run of calendar months with an event, from three" do
      days = %w[2025-11-02 2025-12-20 2026-01-05 2026-01-25 2026-02-14 2026-04-01]

      assert_equal 4, feat(days.map { |day| row(day) }, :month_streak).count
      assert_nil feat(%w[2026-01-05 2026-02-05].map { |day| row(day) }, :month_streak)
    end

    test "wins: the last milestone reached (the first win is one), none before a win" do
      assert_equal 1, feat([row("2026-01-10", position: 1)], :wins).count
      assert_equal 3, feat(%w[2026-01-10 2026-02-10 2026-03-10 2026-04-10].map { |d| row(d, position: 1) }, :wins).count
      assert_nil feat([row("2026-01-10", position: 2)], :wins)
    end

    test "tables won in a row across events, a bye neither counts nor breaks it, from three" do
      rows = [row("2026-01-10", games: [[1, :win], [2, :win]]),
              row("2026-02-10", games: [[3, :bye], [4, :win], [1, :loss], [2, :win]]),
              row("2026-03-10", games: [[2, :win], [3, :win], [4, :draw]])]

      assert_equal 3, feat(rows, :table_streak).count
      assert_nil feat([row("2026-01-10", games: [[1, :win], [2, :win], [3, :loss]])], :table_streak)
    end

    test "wins from seat 4: swiss tables won sitting fourth" do
      rows = [row("2026-01-10", games: [[4, :win], [4, :loss], [1, :win]]), row("2026-02-10", games: [[4, :win]])]

      assert_equal 2, feat(rows, :seat_four_wins).count
      assert_nil feat([row("2026-01-10", games: [[3, :win]])], :seat_four_wins)
    end

    test "the largest field the player made the cut in" do
      rows = [row("2026-01-10", made_cut: true, participants: 40), row("2026-02-10", made_cut: false, participants: 90),
              row("2026-03-10", made_cut: true, participants: 72)]

      assert_equal 72, feat(rows, :big_cut).count
      assert_nil feat([row("2026-01-10", participants: 90)], :big_cut)
    end

    test "swiss without a loss: events whose swiss games had no loss (a bye alone is not enough)" do
      rows = [row("2026-01-10", games: [[1, :win], [2, :draw], [3, :bye]]),
              row("2026-02-10", games: [[1, :win], [2, :loss]]),
              row("2026-03-10", games: [[1, :bye]]), row("2026-04-10", games: [[2, :win]])]

      assert_equal 2, feat(rows, :clean_swiss).count
    end

    test "the peak Elo when given, the commanders played from three" do
      rows = %w[Kinnan Tymna Najeela Kinnan].each_with_index.map { |name, i| row("2026-0#{i + 1}-10", commander: name) }

      assert_equal 1712, feat(rows, :peak_elo, peak_elo: 1712).count
      assert_nil feat(rows, :peak_elo)
      assert_equal 3, feat(rows, :commanders).count
      assert_nil feat(rows.first(2), :commanders)
    end

    test "events: the last milestone reached, then the next one locked with what is left" do
      rows = Array.new(12) { |i| row(format("2026-%02d-10", i + 1)) }

      assert_equal 10, feat(rows, :events).count
      locked = feat(rows, :events_next)
      assert_equal [25, 13], [locked.count, locked.left]
      assert_nil feat(rows.first(9), :events)
      assert_equal([10, 1], feat(rows.first(9), :events_next).then { |f| [f.count, f.left] })
    end

    test "wins: the next milestone locked with what is left, the first win before any" do
      rows = [row("2026-01-10", position: 1), row("2026-02-10", position: 1)]

      assert_equal([3, 1], feat(rows, :wins_next).then { |f| [f.count, f.left] })
      none = feat([row("2026-01-10", position: 5)], :wins_next)
      assert_equal [1, 1], [none.count, none.left]
      assert none.locked?
    end

    test "feats reached come first in a fixed order, the locked ones last, each with its tone and icon" do
      rows = [row("2026-01-10", position: 1, made_cut: true, participants: 30,
                                games: [[4, :win], [1, :win], [2, :win]]),
              row("2026-02-10", position: 3, made_cut: true, participants: 20, games: [[3, :win]]),
              row("2026-03-10", made_cut: false)]

      feats = Feats.call(rows)

      assert_equal %i[cut_streak month_streak wins table_streak seat_four_wins big_cut clean_swiss events_next
                      wins_next], feats.map(&:key)
      assert_equal ([false] * 7) + ([true] * 2), feats.map(&:locked?)
      assert_equal %w[gold white gold silver gold bronze bronze white gold], feats.map(&:tone)
      assert_equal %w[flame cal trophy bolt seat crowd shield flag trophy], feats.map(&:icon)
      assert_equal [false, true], feats.values_at(5, 6).map(&:badge?)
    end

    private

    def feat(rows, key, **) = Feats.call(rows, **).find { |f| f.key == key }

    # A finished tournament on `day`; attrs: position, made_cut, participants, games (swiss games), commander.
    def row(day, **attrs)
      attrs = { position: nil, made_cut: false, participants: 16, commander: nil }.merge(attrs)
      History::Row.new(event: Event.new("Event #{day}", Time.zone.parse(day)), wins: 0, losses: 0, draws: 0, games: 0,
                       seats: nil, decklist_visible: false, decklist: nil, cut_size: nil, organizer_name: "",
                       format_line: "", season: nil, round_seats: nil, kind: "tournament",
                       swiss_games: attrs.delete(:games), **attrs)
    end
  end
end
