# frozen_string_literal: true

require "test_helper"

# The dashboard table's short dates (owner, 2026-12-23): no year while the day can only be one, Today by name.
class OrganizerDashboardTableHelperTest < ActionView::TestCase
  setup { travel_to Time.zone.local(2026, 12, 23, 9) }

  def event(start, finish = nil, **attributes)
    Tournament.new(start_time: start, end_time: finish, **attributes)
  end

  def at(*parts) = Time.zone.local(*parts)

  test "the day and the hour, without the year" do
    assert_equal ["2 Jan", "10:00"], dashboard_when(event(at(2027, 1, 2, 10), at(2027, 1, 2, 21)))
    assert_equal ["28 Nov", "10:00"], dashboard_when(event(at(2026, 11, 28, 10)))
  end

  test "today is said by name, in the event's own time zone" do
    assert_equal ["Today", "09:00"], dashboard_when(event(at(2026, 12, 23, 9), at(2026, 12, 23, 22)))

    late = Tournament.new(time_zone: "Asia/Tokyo")
    late.start_time = "2026-12-23 23:00"
    assert_equal ["Today", "23:00"], dashboard_when(late)
  end

  test "days apart are one span, the month once when both share it" do
    assert_equal ["20 – 21 Feb", nil], dashboard_when(event(at(2027, 2, 20, 9), at(2027, 2, 21, 21)))
    assert_equal ["1 Dec – 31 Jan", nil], dashboard_when(event(at(2026, 12, 1, 9), at(2027, 1, 31, 21)))
  end

  test "a day far away keeps its year" do
    assert_equal ["23 Dec 2027", "10:00"], dashboard_when(event(at(2027, 12, 23, 10)))
    assert_equal ["3 Mar 2026", "10:00"], dashboard_when(event(at(2026, 3, 3, 10)))
    assert_equal ["1 Mar – 2 Apr 2025", nil], dashboard_when(event(at(2025, 3, 1, 10), at(2025, 4, 2, 10)))
    assert_equal ["28 Dec 2024 – 3 Jan 2025", nil], dashboard_when(event(at(2024, 12, 28, 10), at(2025, 1, 3, 10)))
  end

  test "without a date it says so" do
    assert_equal ["No date yet", nil], dashboard_when(event(nil))
    assert_equal ["No date yet", nil], dashboard_when(event(at(2027, 1, 2, 10), date_tba: true))
  end
end
