# frozen_string_literal: true

require "test_helper"

module Circuits
  # The circuit page's calendar (owner, 2026-12-20): the next two dates for the banner and the months of the
  # Calendar view in Next events.
  class CalendarTest < ActiveSupport::TestCase
    setup do
      @organizer = event_organizers(:standard_organizer)
      @today = Date.new(2026, 12, 20)
    end

    test "the banner gets the next two events still to come, by date" do
      travel_to Time.zone.local(2026, 12, 20, 12) do
        far = stage("Far", Date.new(2027, 3, 1))
        soon = stage("Soon", Date.new(2027, 1, 16))
        later = stage("Later", Date.new(2027, 1, 30))
        stage("Played", Date.new(2026, 11, 1))
        calendar = Calendar.new([far, soon, later], today: @today)

        assert_equal [soon, later], calendar.next_dates
      end
    end

    test "a finished event, one whose date is to be announced and one over are never next" do
      travel_to Time.zone.local(2026, 12, 20, 12) do
        finished = stage("Finished early", Date.new(2027, 1, 2))
        finished.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
        tba = stage("Some day", Date.new(2027, 1, 3))
        tba.update!(date_tba: true)
        over = stage("Yesterday", Date.new(2026, 12, 19))
        playing = stage("Today", Date.new(2026, 12, 20))

        assert_equal [playing], Calendar.new([finished, tba, over, playing], today: @today).next_dates
      end
    end

    test "the months run from the earlier of the first event and today to the later of the last and today" do
      calendar = Calendar.new([stage("A", Date.new(2027, 1, 16)), stage("B", Date.new(2027, 3, 2))], today: @today)

      assert_equal [Date.new(2026, 12, 1), Date.new(2027, 1, 1), Date.new(2027, 2, 1), Date.new(2027, 3, 1)],
                   calendar.months
      past = Calendar.new([stage("Old", Date.new(2026, 10, 4))], today: @today)
      assert_equal [Date.new(2026, 10, 1), Date.new(2026, 11, 1), Date.new(2026, 12, 1)], past.months
      assert_equal [Date.new(2026, 12, 1)], Calendar.new([], today: @today).months
    end

    test "it opens on the month of the next event, else today's" do
      travel_to Time.zone.local(2026, 12, 20, 12) do
        events = [stage("Old", Date.new(2026, 10, 4)), stage("Next", Date.new(2027, 2, 13))]

        assert_equal Date.new(2027, 2, 1), Calendar.new(events, today: @today).opening_month
        assert_equal Date.new(2026, 12, 1), Calendar.new(events.first(1), today: @today).opening_month
      end
    end

    test "a day lists its events, and an event played or over is marked played" do
      travel_to Time.zone.local(2026, 12, 20, 12) do
        one = stage("One", Date.new(2027, 1, 16))
        two = stage("Two", Date.new(2027, 1, 16))
        old = stage("Old", Date.new(2026, 10, 4))
        calendar = Calendar.new([one, two, old], today: @today)

        assert_equal [one, two], calendar.events_on(Date.new(2027, 1, 16))
        assert_empty calendar.events_on(Date.new(2027, 1, 17))
        assert calendar.played?(old)
        assert_not calendar.played?(one)
      end
    end

    private

    def stage(name, day)
      start = Time.zone.local(day.year, day.month, day.day, 10)
      Tournament.create!(name: name, event_organizer: @organizer, state: :registration_open,
                         start_time: start, end_time: start + 8.hours)
    end
  end
end
