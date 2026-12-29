# frozen_string_literal: true

require "test_helper"

module Circuits
  class RulesTest < ActiveSupport::TestCase
    test "the defaults are cEDH PT Nationals 2026" do
      rules = Rules.new(Rules::DEFAULT)

      assert_predicate rules, :valid?
      assert_equal "by_size", rules.mode
      assert_equal 1, rules.participation
      assert_equal 3, rules.best_results
      assert_predicate rules, :split_final?
      assert_equal [1000, 50, 20], rules.tier_for(3).values_at(:first, :second_to_fourth, :rest_of_cut)
      assert_equal "Bronze", rules.tier_for(24)[:name]
      assert_equal "Silver", rules.tier_for(25)[:name]
      assert_equal [1000, 100, 40], rules.tier_for(39).values_at(:first, :second_to_fourth, :rest_of_cut)
      assert_equal "Gold", rules.tier_for(40)[:name]
      assert_equal 200, rules.tier_for(400)[:second_to_fourth]
    end

    test "fixed mode has one table for every field size" do
      rules = Rules.new(Rules::DEFAULT.merge("mode" => "fixed", "tiers" => [Rules.default_fixed_tier]))

      assert_predicate rules, :valid?
      assert_equal [1000, 100, 40], rules.tier_for(5).values_at(:first, :second_to_fourth, :rest_of_cut)
      assert_equal rules.tier_for(5), rules.tier_for(500)
    end

    test "string or symbol keys, tiers sorted by size, blank best results counts everything" do
      rules = Rules.new(mode: "by_size", participation: "2", best_results: "", split_final: "0",
                        tiers: [
                          { name: "Big", min_players: "30", first: "50", second_to_fourth: "5", rest_of_cut: "1" },
                          { name: "Small", min_players: "1", first: "10", second_to_fourth: "2", rest_of_cut: "0" }
                        ])

      assert_predicate rules, :valid?, rules.errors.inspect
      assert_equal %w[Small Big], rules.tiers.pluck(:name)
      assert_nil rules.best_results
      assert_not rules.split_final?
      assert_equal 2, rules.participation
      assert_equal "Big", rules.tier_for(30)[:name]
    end

    test "broken rules are refused, never read as zero" do
      base = Rules::DEFAULT
      tier = base["tiers"].first
      broken = {
        "unknown mode" => base.merge("mode" => "weird"),
        "no tier" => base.merge("tiers" => []),
        "blank points" => base.merge("tiers" => [tier.merge("first" => "")]),
        "negative points" => base.merge("tiers" => [tier.merge("rest_of_cut" => -1)]),
        "duplicate sizes" => base.merge("tiers" => [tier, tier.merge("name" => "Again")]),
        "lowest tier above 1" => base.merge("tiers" => [tier.merge("min_players" => 5)]),
        "best results zero" => base.merge("best_results" => 0),
        "negative participation" => base.merge("participation" => -1),
        "not a number" => base.merge("participation" => "abc")
      }
      broken.each do |label, hash|
        rules = Rules.new(hash)
        assert_not rules.valid?, label
        assert_predicate rules.errors, :any?, label
      end
    end

    test "a circuit starts with the defaults and refuses broken rules" do
      circuit = Circuit.create!(name: "New", event_organizer: event_organizers(:standard_organizer))
      assert_equal Rules::DEFAULT, circuit.reload.points_rules
      assert_equal "Gold", circuit.rules.tier_for(40)[:name]

      circuit.points_rules = Rules::DEFAULT.merge("mode" => "weird")
      assert_not circuit.valid?
      assert_predicate circuit.errors[:points_rules], :any?
    end

    test "a circuit takes five tiers at most, and one that had more still saves the rest of its form" do
      tiers = ->(count) { Array.new(count) { |n| Rules::DEFAULT["tiers"].first.merge("min_players" => (n * 10) + 1) } }
      circuit = Circuit.create!(name: "Tiers", event_organizer: event_organizers(:standard_organizer))
      assert circuit.update(points_rules: Rules::DEFAULT.merge("tiers" => tiers.call(5)))
      assert_not circuit.update(points_rules: Rules::DEFAULT.merge("tiers" => tiers.call(6)))
      assert_equal ["tiers.too_many"], circuit.errors[:points_rules]
      circuit.update_column(:points_rules, Rules::DEFAULT.merge("tiers" => tiers.call(6))) # rubocop:disable Rails/SkipsModelValidations
      assert circuit.reload.update(name: "Another name")
    end

    test "points and sizes have a ceiling, so a typo can never overflow the standings" do
      big = Rules::DEFAULT.deep_dup
      big["tiers"][0]["first"] = 100_000_001
      assert_not Rules.new(big).valid?

      huge = Rules::DEFAULT.deep_dup
      huge["tiers"][2]["min_players"] = 100_000
      assert_not Rules.new(huge).valid?

      top = Rules::DEFAULT.deep_dup
      top["tiers"][0]["first"] = Rules::MAX_POINTS
      assert_predicate Rules.new(top), :valid?
    end
  end
end
