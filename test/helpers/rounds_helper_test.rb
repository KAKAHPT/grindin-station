# frozen_string_literal: true

require "test_helper"

class RoundsHelperTest < ActionView::TestCase
  test "remaining time as mm:ss" do
    travel_to Time.zone.parse("2026-11-04 12:00:00") do
      assert_equal "40:00", clock_text(10.minutes.ago, 50 * 60)
    end
  end

  test "time up: the word Overtime and the time over, counting up, from the first second after 00:00" do
    travel_to Time.zone.parse("2026-11-04 12:00:00") do
      assert_equal "00:00", clock_text(50.minutes.ago, 50 * 60)
      assert_equal ["over", "Overtime 00:01"], face(clock_text((50.minutes + 1.second).ago, 50 * 60))
      assert_equal ["over", "Overtime 10:00"], face(clock_text(60.minutes.ago, 50 * 60))
    end
  end

  test "a table's extra time counts down first, then Overtime starts at zero" do
    travel_to Time.zone.parse("2026-11-04 12:00:00") do
      assert_equal "10:00", clock_text(40.minutes.ago, 50 * 60, extra: 300)
      assert_equal ["extra", "Extra time 04:00"], face(clock_text(51.minutes.ago, 50 * 60, extra: 300))
      assert_equal ["over", "Overtime 01:00"], face(clock_text(56.minutes.ago, 50 * 60, extra: 300))
    end
  end

  test "a round nobody closed stops at 99:59 of overtime, so the clock keeps its size" do
    assert_equal ["over", "Overtime 99:59"], face(clock_text(3.days.ago, 50 * 60))
  end

  test "seconds that are not whole minutes" do
    travel_to Time.zone.parse("2026-11-04 12:00:00") do
      assert_equal "05:00", clock_text(30.seconds.ago, 330)
    end
  end

  test "a closed round shows how long it took as m:ss" do
    started = Time.zone.parse("2026-11-04 12:00:00")
    assert_equal "72:05", finished_clock_text(started, started + 72.minutes + 5.seconds)
    assert_equal "5:09", finished_clock_text(started, started + 5.minutes + 9.seconds)
  end

  test "an untimed round shows the elapsed time" do
    travel_to Time.zone.parse("2026-11-04 12:00:00") do
      assert_equal "01:30", clock_text(90.seconds.ago, nil)
    end
  end

  private

  def face(html)
    span = Nokogiri::HTML5.fragment(html).at_css(".clk")
    [span["class"][/clk-(\w+)/, 1], span.text]
  end
end
