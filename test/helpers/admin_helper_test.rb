# frozen_string_literal: true

require "test_helper"

class AdminHelperTest < ActionView::TestCase
  test "sparkline draws one bar per value, the largest one the full height" do
    bars = Nokogiri::HTML.fragment(sparkline([0, 5, 10], width: 100, height: 20)).css("svg.sparkline rect")

    assert_equal 3, bars.size
    assert_equal %w[0.0 34.0 68.0], bars.pluck("x")
    assert_equal %w[32.0 32.0 32.0], bars.pluck("width")
    assert_equal %w[1.0 10.0 20.0], bars.pluck("height"), "a zero keeps a 1 px stub on the base line"
    assert_equal %w[19.0 10.0 0.0], bars.pluck("y")
  end

  test "sparkline of all zeros is a row of stubs on the base line" do
    bars = Nokogiri::HTML.fragment(sparkline([0, 0])).css("rect")

    assert_equal %w[1.0 1.0], bars.pluck("height")
    assert_equal %w[27.0 27.0], bars.pluck("y")
  end
end
