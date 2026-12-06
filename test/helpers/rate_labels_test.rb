# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-06: a rate shows its decimal only when it matters. A full 100 is always "100%"; a table shows one
# decimal on every other rate when any of its rates needs it (20.0% beside 22.1%), and none otherwise.
class RateLabelsTest < ActionView::TestCase
  include TournamentsHelper

  test "a full 100 never shows a decimal" do
    assert_equal "100%", rate_label(1)
    assert_equal "100%", rate_label(1, decimals: false)
    assert_equal "100%", win_rate_label(0.9996)
  end

  test "the other rates show one decimal, or none when the table needs none" do
    assert_equal "20.0%", rate_label(0.2)
    assert_equal "99.4%", rate_label(0.994)
    assert_equal "20%", rate_label(0.2, decimals: false)
    assert_equal "–", win_rate_label(nil, decimals: false)
  end

  test "a table needs decimals only when one of its rates is not a whole percentage" do
    assert rates_need_decimals?([0.2, 0.221, nil])
    assert rates_need_decimals?([1.0 / 3])
    assert_not rates_need_decimals?([0.2, 0.5, 1, 0, nil])
    assert_not rates_need_decimals?([])
  end
end
