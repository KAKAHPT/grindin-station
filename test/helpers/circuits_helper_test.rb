# frozen_string_literal: true

require "test_helper"

class CircuitsHelperTest < ActionView::TestCase
  test "the default rules read as three tiers and one line of extras, in English and Portuguese" do
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT)

    assert_equal [
      "Bronze · up to 24 players: 1st 1000 · 2nd–4th 50 · rest of the top cut 20",
      "Silver · 25 to 39 players: 1st 1000 · 2nd–4th 100 · rest of the top cut 40",
      "Gold · 40 or more players: 1st 1000 · 2nd–4th 200 · rest of the top cut 80",
      "1 point for playing without a place · the best 3 results count · " \
      "split final: the final table gets the 2nd–4th points"
    ], circuit_rules_lines(rules)

    I18n.with_locale(:pt) do
      assert_equal "Bronze · até 24 jogadores: 1.º 1000 · 2.º a 4.º 50 · resto do top cut 20",
                   circuit_rules_lines(rules).first
    end
  end

  test "a fixed table reads as one line for every event; no best X means every result counts" do
    fixed = { "mode" => "fixed", "tiers" => [Circuits::Rules.default_fixed_tier], "best_results" => nil,
              "split_final" => false, "participation" => 2 }
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT.merge(fixed))

    assert_equal ["Every event: 1st 1000 · 2nd–4th 100 · rest of the top cut 40",
                  "2 points for playing without a place · every result counts"], circuit_rules_lines(rules)
  end

  test "places are shared only when points, best result and events counted are all equal" do
    rows =
      [[300, 100, 3], [200, 100, 2], [200, 100, 2], [100, 50, 2], [100, 60, 1]].map do |points, best, counted|
        CircuitStanding.new(points: points, best_result: best, events_counted: counted)
      end

    assert_equal [1, 2, 2, 4, 5], circuit_places(rows)
  end

  test "events read as played, with how many count when best X leaves some out" do
    assert_equal "4 (3 count)", circuit_events(CircuitStanding.new(events_count: 4, events_counted: 3))
    assert_equal "2", circuit_events(CircuitStanding.new(events_count: 2, events_counted: 2))
    # A row written before events_counted existed (0) reads as the events played until the next rebuild.
    assert_equal "4", circuit_events(CircuitStanding.new(events_count: 4, events_counted: 0))
  end
end
