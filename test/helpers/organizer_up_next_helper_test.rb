# frozen_string_literal: true

require "test_helper"

# Up next's Calendar and Week views on Organizer mode's dashboard (owner's option A, 2026-12-15).
class OrganizerUpNextHelperTest < ActionView::TestCase
  include OrganizerDashboardHelper

  Ev = Struct.new(:name, :start_time)

  def at(date) = Ev.new(date.to_s, date && Time.zone.local(date.year, date.month, date.day, 19))

  test "Week puts each event in earlier, this week, next week, later or no date, in that order" do
    today = Date.new(2026, 12, 16) # a Wednesday: this week runs Monday 14 to Sunday 20
    dates = [Date.new(2027, 1, 9), Date.new(2026, 12, 21), nil, Date.new(2026, 12, 20), Date.new(2026, 12, 13),
             Date.new(2026, 12, 14), Date.new(2026, 12, 27), Date.new(2026, 12, 28)]
    events = dates.map { |date| at(date) }

    weeks = up_next_weeks(events, today)

    assert_equal %i[earlier this_week next_week later no_date], weeks.map(&:first)
    assert_equal %w[2026-12-13], weeks.assoc(:earlier).last.map(&:name)
    assert_equal %w[2026-12-20 2026-12-14], weeks.assoc(:this_week).last.map(&:name), "keeps the list's order"
    assert_equal %w[2026-12-21 2026-12-27], weeks.assoc(:next_week).last.map(&:name)
    assert_equal %w[2027-01-09 2026-12-28], weeks.assoc(:later).last.map(&:name)
  end

  test "the Calendar's months run from this month or the first event's to the last event's" do
    today = Date.new(2026, 12, 16)

    assert_equal [Date.new(2026, 12, 1)], up_next_months([], today)
    assert_equal [Date.new(2026, 11, 1), Date.new(2026, 12, 1), Date.new(2027, 1, 1), Date.new(2027, 2, 1)],
                 up_next_months([at(Date.new(2027, 2, 3)), at(Date.new(2026, 11, 30)), at(nil)], today)
  end

  test "a month's grid starts on Monday and every week has seven places" do
    grid = up_next_month_grid(Date.new(2026, 12, 1)) # 1 December 2026 is a Tuesday

    assert_equal [nil, Date.new(2026, 12, 1)], grid.first.first(2)
    assert(grid.all? { |week| week.size == 7 })
    assert_equal Date.new(2026, 12, 31), grid.flatten.compact.last
    assert_equal 31, grid.flatten.compact.size
  end
end
