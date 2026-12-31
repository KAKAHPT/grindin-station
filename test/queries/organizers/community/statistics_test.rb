# frozen_string_literal: true

require "test_helper"

module Organizers
  class Community
    class StatisticsTest < ActiveSupport::TestCase
      include CommunityWorld
      include Collaborators

      setup do
        travel_to Time.zone.local(2026, 12, 31, 12)
        @organizer = other_organizer
        @rita = community_player("Rita", country: "PT", elo: 1648)
        @marek = community_player("Marek", country: "PL", elo: 1500)
      end

      def statistics = Community.new(@organizer).statistics

      test "players per month: each once a month, and who came for the first time" do
        played([@rita, "By hand"], on: "2026-10-05")
        played([@rita, @marek], on: "2026-12-05")
        played([@rita], on: "2026-12-20")
        months = statistics.months(6)

        assert_equal((7..12).map { |month| Date.new(2026, month, 1) }, months.map(&:first_day))
        assert_equal [0, 0, 0, 1, 0, 2], months.map(&:players)
        assert_equal [0, 0, 0, 1, 0, 1], months.map(&:first_time)
      end

      test "a tournament played before the date it says counts on the day its first round started" do
        played([@marek], on: "2026-11-20")
        ahead = played([@rita], on: "2027-06-30", registered: Time.zone.local(2026, 12, 18, 12))
        tba = played([@rita], on: "2027-03-10", date_tba: true)
        [ahead, tba].zip([20, 5]) do |event, day|
          SwissRound.create!(event: event, number: 1, started_at: Time.zone.local(2026, 12, day, 10))
        end

        assert_equal [Date.new(2026, 12, 1), 1, 1], statistics.months(6).last.to_h.values
        rita = Community.new(@organizer).members.find { |member| member.player_id == @rita.id }
        assert_equal [Date.new(2026, 12, 5), Date.new(2026, 12, 20)], [rita.first_on, rita.last_on]
        assert_equal Date.new(2026, 12, 20), Community.new(@organizer).champions.rows.first.last_on
        assert_equal({ earlier: 0, weeks: 0, week: 1, day: 2 }, statistics.registration)
      end

      test "a tournament with a date ahead and no round started counts when it ended" do
        event = played([@rita], on: "2027-06-30")
        event.update_columns(updated_at: Time.zone.local(2026, 12, 30, 12)) # rubocop:disable Rails/SkipsModelValidations

        assert_equal Date.new(2026, 12, 30), Community.new(@organizer).members.sole.last_on
      end

      test "a first time before the months shown is no first time in them; an unknown span is six" do
        played([@rita], on: "2025-02-01")
        played([@rita], on: "2026-12-05")

        assert_equal([1, 0], statistics.months(6).last.then { |month| [month.players, month.first_time] })
        assert_equal([6, 12, 24, 6], [6, 12, 24, 7].map { |span| statistics.months(span).size })
        assert_equal 1, statistics.months(24).sum(&:first_time)
      end

      test "a square stands for as many players as keeps the fullest month at eighteen" do
        assert_equal([4, 4, 4, 8, 8, 12], [0, 1, 72, 73, 144, 145].map { |players| Squares.scale(players) })
        assert_equal([[6, 2], [1, 0], [1, 1], [2, 1], [0, 0], [3, 3]],
                     [[21, 8], [3, 1], [3, 2], [5, 1], [0, 0], [12, 12]].map { |all, first| Squares.of(all, first, 4) })
        assert_equal [2, 1], Squares.of(8, 7, 4), "somebody came back, so one square stays plain"
      end

      test "the four groups add up to the total" do
        played([@rita, @marek])
        played([@rita], on: "2026-11-01")
        played([community_player("Away")], on: "2026-01-01")

        assert_equal({ first: 1, returning: 1, regular: 0, away: 1 }, statistics.regularity)
        assert_equal Community.new(@organizer).members.size, statistics.regularity.values.sum
      end

      test "countries, most players first" do
        played([@rita, @marek, community_player("Ana", country: "PT"),
                community_player("Hidden", country: "RO", visibility: "private"), community_player("Nowhere")])

        assert_equal([["PT", 2], ["PL", 1]], statistics.countries.map { |row| [row.code, row.players] })
      end

      test "Elo in three parts with its average, and the three highest, hidden profiles left out" do
        others = { "A" => 1499.4, "B" => 1600, "C" => 1600.6 }.map { |name, elo| community_player(name, elo: elo) }
        played([@rita, @marek, *others, community_player("Hidden", elo: 1999, visibility: "private")])

        assert_equal [1, 2, 2, 1570], statistics.elo.to_h.values_at(:under, :middle, :over, :average)
        assert_equal %w[Rita C B], statistics.highest.map(&:name)
      end

      test "when they register: entries, those the staff added left out" do
        start = Time.zone.local(2026, 12, 28, 10)
        [29.days, 28.days, 7.days, 6.days, 1.day, 3.hours, -1.hour].each do |before|
          played([@rita], registered: start - before)
        end
        played([@marek, "By hand"], registered: start - 2.days).event_participants
          .update_all(added_by_organizer: true) # rubocop:disable Rails/SkipsModelValidations
        played([@marek], registered: start - 2.days).event_participants
          .update_all(added_by_email: true) # rubocop:disable Rails/SkipsModelValidations

        assert_equal({ earlier: 1, weeks: 2, week: 2, day: 2 }, statistics.registration)
      end
    end
  end
end
