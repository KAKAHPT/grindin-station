# frozen_string_literal: true

require "test_helper"

module Organizer
  # Closing Organizer mode's alerts (owner, 2026-12-10): the X on one alert and Dismiss all, both in place.
  class DashboardAlertsDismissTest < ActionDispatch::IntegrationTest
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

    test "each alert floats on its own with an X that dismisses it" do
      call = notice("judge_call", @tournament, 1.minute)

      get organizer_root_path

      assert_select "[data-organizer-alerts] [data-alert='#{call.id}'] form[action=?] button[data-alert-dismiss]",
                    dismiss_notification_path(call, alert: 1)
    end

    test "dismissing an alert marks it read and redraws the alerts in place, the next one moving up" do
      first = notice("judge_call", @tournament, 1.minute)
      6.times { |i| notice("league_table_stale", @league, (i + 2).minutes) }

      patch dismiss_notification_path(first, alert: 1), as: :turbo_stream

      assert first.reload.read_at
      assert_includes response.body, %(<turbo-stream action="replace" target="organizer_alerts">)
      stream = Nokogiri::HTML5.fragment(response.body)
      assert_equal 5, stream.css("[data-alert]").size
      assert_equal "6", stream.at_css("[data-alerts-count]").text.strip
    end

    test "dismissing the last alert takes the strip away" do
      only = notice("judge_call", @tournament, 1.minute)

      patch dismiss_notification_path(only, alert: 1), as: :turbo_stream

      html = Nokogiri::HTML5.fragment(response.body)
      assert_empty html.css("[data-organizer-alerts]")
      assert html.at_css("#organizer_alerts")
    end

    test "Dismiss all closes every alert, never the other notices" do
      alerts = [notice("judge_call", @tournament, 1.minute), notice("league_table_stale", @league, 2.minutes)]
      other = notice("round_published", @tournament, 3.minutes)

      get organizer_root_path
      assert_select "[data-organizer-alerts] form[action=?] button[data-alerts-dismiss-all]",
                    dismiss_alerts_notifications_path

      patch dismiss_alerts_notifications_path, as: :turbo_stream

      assert(alerts.all? { |alert| alert.reload.read_at })
      assert_nil other.reload.read_at
      html = Nokogiri::HTML5.fragment(response.body)
      assert_empty html.css("[data-organizer-alerts]")
      assert html.at_css("#organizer_alerts")
    end
  end
end
