# frozen_string_literal: true

require "test_helper"

module Organizer
  # Alerts on top of Organizer mode (owner, 2026-12-10): the organizer's unread notices about their events, the ones
  # waiting for a decision first, each a click away from the place where it is dealt with.
  class DashboardAlertsTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      @user.update!(password: "password123")
      @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    def notice(kind, subject, ago)
      Notification.create!(user: @user, kind: kind, subject: subject, created_at: ago.ago)
    end

    test "unread organizer notices show on top, the ones waiting for a decision first" do
      stale = notice("league_table_stale", @league, 1.minute)
      call = notice("judge_call", @tournament, 2.hours)
      notice("round_published", @tournament, 1.minute) # a player's notice, not an alert
      notice("league_cancel_requested", @league, 1.minute).update!(read_at: Time.current)

      get organizer_root_path

      assert_select "[data-organizer-alerts] [data-alert]", 2
      assert_equal call.id, css_select("[data-organizer-alerts] [data-alert]").first["data-alert"]
      assert_select "[data-alert='#{call.id}'][data-urgent] [data-alert-sign=warning]"
      assert_select "[data-alert='#{stale.id}']:not([data-urgent]) [data-alert-sign=info]"
      assert_select "[data-alert='#{call.id}'] [data-alert-to]", text: I18n.t("organizer.alerts.to.judge_call")
      assert_select "[data-organizer-alerts] a[href=?]", notifications_path
    end

    test "the alerts sit under the banner and Up next (owner's option A, 2026-12-15)" do
      notice("judge_call", @tournament, 1.minute)

      get organizer_root_path

      banner, up_next, alerts =
        %w[data-dashboard-profile data-dashboard-up-next data-organizer-alerts]
          .map { |mark| response.body.index(mark) }
      assert_operator banner, :<, up_next
      assert_operator up_next, :<, alerts
    end

    test "panel order (owner's option A, 2026-12-15): the bar with Create, the figures, Up next, then the activity" do
      notice("judge_call", @tournament, 1.minute)

      get organizer_root_path

      marks = %w[data-dashboard-profile data-dashboard-create data-dashboard-counters data-dashboard-up-next
                 data-organizer-alerts data-dashboard-happened]
      in_page = marks.sort_by { |mark| response.body.index(mark) }
      assert_equal marks, in_page
      assert_select "[data-dashboard-up-next] [data-dashboard-create]", count: 0
    end

    test "at most five alerts, with the count of all of them" do
      6.times { |i| notice("league_table_stale", @league, (i + 1).minutes) }

      get organizer_root_path

      assert_select "[data-organizer-alerts] [data-alert]", 5
      assert_select "[data-organizer-alerts] [data-alerts-count]", text: "6"
    end

    test "no alerts, no strip" do
      get organizer_root_path

      assert_select "[data-organizer-alerts]", count: 0
    end

    test "opening an alert marks it read and goes where it is dealt with" do
      call = notice("judge_call", @tournament, 1.minute)

      post open_notification_path(call)

      assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
      assert call.reload.read_at
    end

    test "a league request opens the organizer's league page" do
      cancel = notice("league_cancel_requested", @league, 1.minute)

      post open_notification_path(cancel)

      assert_redirected_to organizer_league_path(@league)
    end

    test "nobody opens someone else's notice" do
      other = Notification.create!(user: users(:player_one), kind: "judge_call", subject: @tournament)

      post open_notification_path(other)

      assert_response :not_found
      assert_nil other.reload.read_at
    end
  end
end
