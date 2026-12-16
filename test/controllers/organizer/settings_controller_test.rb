# frozen_string_literal: true

require "test_helper"

module Organizer
  # Organizer mode → Settings (owner, 2026-12-10): for now one switch, the alerts on top of the dashboard.
  class SettingsControllerTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      @user.update!(password: "password123")
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    test "the side menu leads to Settings, where the alerts are on by default" do
      get organizer_root_path
      assert_select "[data-organizer-sidebar] a[href=?][data-sidebar-line=settings]", organizer_settings_path

      get organizer_settings_path

      assert_response :success
      assert_select "h1", "Settings"
      assert_select "[data-organizer-settings]", text: /Show alerts on the dashboard/
      assert_select "[data-organizer-settings] input[type=checkbox][name=?][checked]", "user[organizer_alerts]"
    end

    test "with the alerts off the dashboard shows none, and the bell keeps its notices" do
      call = Notification.create!(user: @user, kind: "judge_call", subject: @tournament)

      patch organizer_settings_path, params: { user: { organizer_alerts: "0" } }

      assert_redirected_to organizer_settings_path
      assert_not @user.reload.organizer_alerts
      get organizer_root_path
      assert_select "[data-organizer-alerts]", count: 0
      assert_nil call.reload.read_at
    end

    test "turning them back on shows them again" do
      @user.update!(organizer_alerts: false)
      Notification.create!(user: @user, kind: "judge_call", subject: @tournament)

      patch organizer_settings_path, params: { user: { organizer_alerts: "1" } }

      get organizer_root_path
      assert_select "[data-organizer-alerts] [data-alert]", count: 1
    end

    test "each kind of alert has its own tick, all ticked at first" do
      get organizer_settings_path

      OrganizerAlerts::KINDS.each do |kind|
        assert_select "[data-organizer-settings] input[type=checkbox][name=?][value=?][checked]",
                      "user[organizer_alert_kinds][]", kind
      end
    end

    test "an unticked kind leaves the dashboard, the others stay" do
      Notification.create!(user: @user, kind: "judge_call", subject: @tournament)
      stale = Notification.create!(user: @user, kind: "league_table_stale", subject: @tournament)
      kept = OrganizerAlerts::KINDS - %w[league_table_stale]

      patch organizer_settings_path, params: { user: { organizer_alerts: "1", organizer_alert_kinds: [""] + kept } }

      assert_equal %w[league_table_stale], @user.reload.organizer_alerts_off
      get organizer_root_path
      assert_select "[data-organizer-alerts] [data-alert]", count: 1
      assert_select "#dashboard_need_you [data-notes-count]", "1"
      post dismiss_all_organizer_activity_dismissals_path, params: { scope: "needs" }, as: :turbo_stream
      assert_nil stale.reload.read_at, "Dismiss all closes only the alerts shown"
    end

    test "nothing ticked shows no alerts; an unknown kind is ignored" do
      Notification.create!(user: @user, kind: "judge_call", subject: @tournament)

      patch organizer_settings_path, params: { user: { organizer_alerts: "1", organizer_alert_kinds: ["", "made_up"] } }

      assert_equal OrganizerAlerts::KINDS.sort, @user.reload.organizer_alerts_off.sort
      get organizer_root_path
      assert_select "[data-organizer-alerts]", count: 0
    end

    test "only that switch is taken from the form" do
      patch organizer_settings_path, params: { user: { organizer_alerts: "1", admin: "1", name: "Changed" } }

      @user.reload
      assert_not @user.admin
      assert_not_equal "Changed", @user.name
    end
  end
end
