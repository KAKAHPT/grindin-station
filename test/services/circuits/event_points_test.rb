# frozen_string_literal: true

require "test_helper"

module Circuits
  # One finished event turned into circuit points with the cEDH PT defaults (Silver: 25-39 players).
  class EventPointsTest < ActiveSupport::TestCase
    include CircuitEventHelper

    setup { @rules = Rules.new(Rules::DEFAULT) }

    test "a 30-player event with a top 10 pays Silver: winner, top 4, rest of the cut, then participation" do
      event = finished_event(players: 30, cut: 10)
      points = EventPoints.new(event, @rules).call

      assert_equal [1000, 100, 100, 100, 40, 40, 40, 40, 40, 40, 1, 1], places(event, points).first(12)
      assert_equal 30, points.size
      assert_equal 1, points[player_at(event, 30)]
    end

    test "a final with no winner is a split: the final table gets the 2nd-4th points" do
      event = finished_event(players: 30, cut: 10, final: :draw)

      assert_equal [100, 100, 100, 100, 40], places(event, EventPoints.new(event, @rules).call).first(5)
    end

    test "the split option off pays the winner even after a drawn final" do
      rules = Rules.new(Rules::DEFAULT.merge("split_final" => false))
      event = finished_event(players: 30, cut: 10, final: :draw)

      assert_equal 1000, EventPoints.new(event, rules).call[player_at(event, 1)]
    end

    test "finished without a cut: places 2-4 still paid, no rest-of-cut points" do
      event = finished_event(players: 30, cut: 0)

      assert_equal [1000, 100, 100, 100, 1, 1], places(event, EventPoints.new(event, @rules).call).first(6)
    end

    test "the tier counts only who played: 23 with a place and 3 without is Bronze" do
      event = finished_event(players: 26, cut: 4, unplaced: 3)
      points = EventPoints.new(event, @rules).call

      assert_equal 23, points.size
      assert_equal [1000, 50, 50, 50, 1], places(event, points).first(5)
    end

    test "a 1v1 final that ends in a draw is never a split" do
      event = finished_event(players: 8, cut: 4, final: :draw, format: "one_v_one")

      assert_equal 1000, EventPoints.new(event, @rules).call[player_at(event, 1)]
    end
    test "a split marked by the organizer pays the final table the 2nd-4th points" do
      event = finished_event(players: 30, cut: 10)
      event.update_column(:split_final, true) # rubocop:disable Rails/SkipsModelValidations

      assert_equal [100, 100, 100, 100, 40], places(event, EventPoints.new(event, @rules).call).first(5)
    end
  end
end
