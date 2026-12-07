# frozen_string_literal: true

require "test_helper"

class CircuitsHelperTest < ActionView::TestCase
  test "the default rules become three tier cards, lowest first, with their points and the extras as pills" do
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT)
    cards = circuit_tier_cards(rules)

    assert_equal %w[Bronze Silver Gold], cards.pluck(:name)
    assert_equal %w[bronze silver gold], cards.pluck(:tone)
    assert_equal ["up to 24 players", "25 to 39 players", "40 or more players"], cards.pluck(:range)
    assert_equal [1000, 200, 80], cards.last[:steps].pluck(:points)
    assert_equal ["1 point for playing without a place", "the best 3 results count",
                  "split final: the final table gets the 2nd–4th points"], circuit_rules_pills(rules)

    I18n.with_locale(:pt) { assert_equal "até 24 jogadores", circuit_tier_cards(rules).first[:range] }
  end

  # Owner, 2026-12-07: a fifth tier is Diamond, a colour of its own, not a second Platinum.
  test "five tiers get five tones, the fifth Diamond" do
    tiers =
      [1, 25, 40, 64, 100].each_with_index.map do |min, index|
        { "name" => "T#{index}", "min_players" => min, "first" => 1000, "second_to_fourth" => 50,
          "rest_of_cut" => 20 }
      end
    rules = Circuits::Rules.new(Circuits::Rules::DEFAULT.merge("tiers" => tiers))

    assert_equal %w[bronze silver gold platinum diamond], circuit_tier_cards(rules).pluck(:tone)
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

  test "events read as played, with how many count when best X leaves some out" do
    assert_equal "4 (3 count)", circuit_events(CircuitStanding.new(events_count: 4, events_counted: 3))
    assert_equal "2", circuit_events(CircuitStanding.new(events_count: 2, events_counted: 2))
    # A row written before events_counted existed (0) reads as the events played until the next rebuild.
    assert_equal "4", circuit_events(CircuitStanding.new(events_count: 4, events_counted: 0))
  end
end
