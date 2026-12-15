# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's dashboard, owner's option A (2026-12-15): Up next as short lines with no pictures and a
  # List · Calendar · Week switch; the figures on top without boxes.
  class DashboardUpNextViewsTest < ActionDispatch::IntegrationTest
    setup do
      travel_to Time.zone.local(2026, 12, 16, 12)
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(start_time: Time.zone.local(2026, 12, 18, 19)) # rubocop:disable Rails/SkipsModelValidations
      user = users(:organizer_user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "Up next has List, Calendar and Week, the List shown first, and no event pictures" do
      get organizer_root_path

      assert_select "[data-dashboard-up-next][data-controller=up-next-view]" do
        assert_select "button[data-view-pick]", 3
        assert_select "button[data-view-pick=list][aria-pressed=true]"
        assert_select "[data-view-panel=list]:not([hidden])"
        assert_select "[data-view-panel=calendar][hidden]"
        assert_select "[data-view-panel=week][hidden]"
        assert_select ".od2-art", count: 0
        assert_select "[style*=background-image]", count: 0
      end
    end

    test "each event is marked once, in the List, and the Calendar and Week carry copies" do
      get organizer_root_path

      assert_select "[data-dashboard-up-next] a[data-event=?]", @tournament.id, count: 1
      assert_select "[data-view-panel=list] a[data-event=?]", @tournament.id
      assert_select "[data-view-panel=week] [data-upn-copy]", minimum: 1
      assert_select "[data-view-panel=calendar] [data-upn-copy]", minimum: 1
    end

    test "the Calendar opens on this month and marks the event's day; Week puts it under This week" do
      get organizer_root_path

      assert_select "[data-view-panel=calendar] [data-cal-month][data-current]", 1 do
        assert_select "[data-cal-title]", text: /December 2026/
        assert_select "button[data-cal-day='18']"
        assert_select "button[data-cal-day='17']", count: 0
        assert_select "[data-cal-today]", text: "16"
        assert_select "li[data-day='18'] [data-upn-copy]"
      end
      assert_select "[data-view-panel=week] [data-week=this_week] [data-upn-copy]", minimum: 1
    end

    test "the figures stay a line of four, Need you first" do
      Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament)

      get organizer_root_path

      assert_equal %w[need_you live registrations this_month],
                   css_select("[data-dashboard-counters] [data-counter]").pluck("data-counter")
    end
  end
end
