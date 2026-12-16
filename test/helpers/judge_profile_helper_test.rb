# frozen_string_literal: true

require "test_helper"

# The judge view's helpers in the new look (2026-12-16): a penalty's part of them all for its bar, and the ruling
# times' marks.
class JudgeProfileHelperTest < ActionView::TestCase
  test "a penalty's part of all the penalties given, rounded" do
    assert_equal "64%", judge_penalty_share(7, 11)
    assert_equal "9%", judge_penalty_share(1, 11)
    assert_equal "100%", judge_penalty_share(3, 3)
  end

  test "no penalties given leaves every bar empty" do
    assert_equal "0%", judge_penalty_share(0, 0)
    assert_equal "0%", judge_penalty_share(0, nil)
  end

  test "each ruling time has its own hidden mark" do
    marks = %i[average longest extra_time].map { |key| judge_ruling_icon(key, "jv-ruling-mark") }
    assert_equal 3, marks.uniq.size
    marks.each do |mark|
      assert_includes mark, 'aria-hidden="true"'
      assert_includes mark, 'class="jv-ruling-mark"'
    end
    assert_raises(KeyError) { judge_ruling_icon(:other, "x") }
  end
end
