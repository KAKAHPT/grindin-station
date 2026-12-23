# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode's dashboard, owner's option A (2026-12-15), kept in the TopDeck-like panel (2026-12-16): the head's
  # List · Calendar · Week switch shows the events table, our calendar or the weeks.
  class DashboardUpNextViewsTest < ActionDispatch::IntegrationTest
    setup do
      travel_to Time.zone.local(2026, 12, 16, 12)
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @tournament.update_columns(start_time: Time.zone.local(2026, 12, 18, 19)) # rubocop:disable Rails/SkipsModelValidations
      user = users(:organizer_user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    test "the switch shows the table first; Calendar and Week are hidden panels with no pictures" do
      get organizer_root_path

      assert_select "[data-organizer-dashboard][data-controller=up-next-view]" do
        assert_select "button[data-view-pick]", 3
        assert_select "button[data-view-pick=list][aria-pressed=true]"
        assert_select "[data-dashboard-events] [data-view-panel=list]:not([hidden]) table.odt-table"
        assert_select "[data-view-panel=calendar][hidden]"
        assert_select "[data-view-panel=week][hidden]"
        assert_select "[style*=background-image]", count: 0
      end
    end

    test "each event is marked once, in the table, and the Calendar and Week carry copies" do
      get organizer_root_path

      assert_select "[data-organizer-dashboard] [data-event=?]", @tournament.id, count: 1
      assert_select "[data-view-panel=list] tr[data-event=?]", @tournament.id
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

    test "a Calendar or Week line has the List's state in words and its ⋯ menu, with no dot and no step in sight" do
      get organizer_root_path

      %w[calendar week].each do |view|
        assert_select "[data-view-panel=#{view}] [data-upn-copy='#{@tournament.id}']" do
          assert_select ".odt-state[data-tone=live]", text: /In play/
          assert_select "i", count: 0
          assert_select "a[data-event-name][href=?]", organizer_tournament_path(@tournament), text: @tournament.name
          assert_select "details[data-dashboard-row-menu] a:first-child[data-next-step][href=?]",
                        organizer_tournament_rounds_path(@tournament)
          assert_select "[data-next-step]", count: 1
        end
      end
    end

    test "the table's Date filter puts the event under This week" do
      get organizer_root_path

      assert_select "tr[data-event=?][data-date=this_week]", @tournament.id
      assert_select "tr[data-event=?][data-start=?]", @tournament.id, @tournament.start_time.to_i.to_s
    end
  end
end
