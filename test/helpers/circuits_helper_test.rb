# frozen_string_literal: true

require "test_helper"

class CircuitsHelperTest < ActionView::TestCase
  test "the default rules become three tier cards, lowest first, with podium steps and the extras as pills" do
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT)
    cards = circuit_tier_cards(rules)

    assert_equal %w[Bronze Silver Gold], cards.pluck(:name)
    assert_equal %w[bronze silver gold], cards.pluck(:tone)
    assert_equal ["up to 24 players", "25 to 39 players", "40 or more players"], cards.pluck(:range)
    assert_equal [1000, 200, 80], cards.last[:steps].pluck(:points)
    assert_equal [100, 45, 28], cards.last[:steps].pluck(:height)
    assert_equal ["1 point for playing without a place", "the best 3 results count",
                  "split final: the final table gets the 2nd–4th points"], circuit_rules_pills(rules)

    I18n.with_locale(:pt) { assert_equal "até 24 jogadores", circuit_tier_cards(rules).first[:range] }
  end

  test "a fixed table is one card for every event; no best X means every result counts" do
    fixed = { "mode" => "fixed", "tiers" => [Circuits::Rules.default_fixed_tier], "best_results" => nil,
              "split_final" => false, "participation" => 2 }
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT.merge(fixed))

    card = circuit_tier_cards(rules).sole
    assert_equal ["Every event", "Any size", "silver"], card.values_at(:name, :range, :tone)
    assert_equal ["2 points for playing without a place", "every result counts"], circuit_rules_pills(rules)
  end

  test "an event's tier follows its registered players; a fixed table or a single tier has none" do
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT)

    assert_equal({ name: "Bronze", tone: "bronze" }, circuit_event_tier(rules, 24))
    assert_equal({ name: "Silver", tone: "silver" }, circuit_event_tier(rules, 25))
    assert_equal({ name: "Gold", tone: "gold" }, circuit_event_tier(rules, 64))

    fixed = Circuits::Rules.new(Circuits::Rules::DEFAULT.merge("mode" => "fixed",
                                                               "tiers" => [Circuits::Rules.default_fixed_tier]))
    assert_nil circuit_event_tier(fixed, 64)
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
