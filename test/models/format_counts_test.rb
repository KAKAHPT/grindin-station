# frozen_string_literal: true

require "test_helper"

class FormatCountsTest < ActiveSupport::TestCase
  test "only cEDH counts for the metagame and has leaderboards until an admin says otherwise" do
    assert_equal ["multiplayer"], FormatCounts.plays(:metagame)
    assert_equal ["multiplayer"], FormatCounts.plays(:leaderboards)
  end

  test "a switch holds for one format and one list" do
    FormatCounts.set!(:metagame, "bracket_4", true)
    FormatCounts.set!(:leaderboards, "casual", true)

    assert_equal %w[multiplayer bracket_4], FormatCounts.plays(:metagame)
    assert_equal %w[multiplayer casual], FormatCounts.plays(:leaderboards)

    FormatCounts.set!(:leaderboards, "casual", false)
    assert_equal ["multiplayer"], FormatCounts.plays(:leaderboards)
  end

  test "cEDH always counts, a 1v1 format never does, an unknown list or format raises" do
    assert FormatCounts.on?(:metagame, "multiplayer")
    assert_not FormatCounts.on?(:metagame, "legacy")
    assert_raises(ArgumentError) { FormatCounts.on?(:nothing, "casual") }
    assert_raises(ArgumentError) { FormatCounts.set!(:metagame, "multiplayer", false) }
    assert_raises(ArgumentError) { FormatCounts.set!(:metagame, "legacy", true) }
  end
end
