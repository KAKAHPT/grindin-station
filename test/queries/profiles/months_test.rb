# frozen_string_literal: true

require "test_helper"

module Profiles
  # The bar of events per month (owner, 2026-12-27), the same for a player and a judge.
  class MonthsTest < ActiveSupport::TestCase
    test "the 24 months up to the newest event, each with its events, the gold ones first" do
      months = Months.of([[Date.new(2026, 12, 20), false, "Lisbon"], [Date.new(2026, 12, 5), true, "Porto"],
                          [Date.new(2026, 10, 3), false, "Braga"], [Date.new(2025, 1, 10), true, "Faro"],
                          [Date.new(2024, 12, 31), true, "Too old"]])

      assert_equal 24, months.size
      assert_equal [Date.new(2025, 1, 1), Date.new(2026, 12, 1)], [months.first.first, months.last.first]
      assert_equal [[true, "Porto"], [false, "Lisbon"]], months.last.last
      assert_empty months[-2].last
      assert_equal [[true, "Faro"]], months.first.last
    end

    test "no events: no months" do
      assert_empty Months.of([])
    end
  end
end
