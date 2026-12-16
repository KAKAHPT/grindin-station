# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-16 (option A of the TopDeck-like panel): the notices are one bar with two halves, Needs you and What
  # happened, each opening its list. Each list ends with its own Dismiss all, which clears that half only: the alerts
  # under Needs you, every line under What happened. The half's count follows every change.
  class ActivityOneDismissAllTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      @user.update!(password: "password123")
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      round = @tournament.rounds.create!(type: SwissRound, number: 1)
      round.update_columns(started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      @alerts = [notice("judge_call", 1.minute), notice("judge_call", 2.minutes)]
      @other = notice("round_published", 1.minute) # a player's notice, never an alert
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    def notice(kind, ago)
      Notification.create!(user: @user, kind: kind, subject: @tournament, created_at: ago.ago)
    end

    def dismiss_all(scope)
      post dismiss_all_organizer_activity_dismissals_path, params: { scope: scope }, as: :turbo_stream
      assert_response :success
      Nokogiri::HTML5.fragment(response.body)
    end

    def targets(stream) = stream.css("turbo-stream").pluck("target")

    test "the bar has two halves, each opening its own list with its own Dismiss all" do
      get organizer_root_path

      assert_select "[data-dashboard-notes][aria-label=?]", "Activity"
      assert_select "[data-dashboard-notes] h2", count: 0
      assert_select ".odt-notes-bar button.odt-half", 2
      assert_select "#dashboard_need_you[data-notes-half=needs][aria-expanded=false]:not([data-empty])" do
        assert_select "[data-notes-count]", text: "2"
      end
      assert_select "#dashboard_happened_half[data-notes-half=happened]:not([data-empty])"
      all = dismiss_all_organizer_activity_dismissals_path
      assert_select "[data-notes-list=needs] .odt-notes-foot form[action=?]", all do
        assert_select "input[type=hidden][name=scope][value=needs]"
        assert_select "button[data-act-dismiss-all=needs]"
      end
      assert_select "[data-notes-list=happened] .odt-notes-foot form[action=?]", all do
        assert_select "input[type=hidden][name=scope][value=happened]"
        assert_select "button[data-act-dismiss-all=happened]"
      end
      assert_select "[data-dashboard-notes] button", text: "Dismiss all", count: 2
    end

    test "under Needs you it clears only the alerts, with their half" do
      stream = dismiss_all("needs")

      assert(@alerts.all? { |alert| alert.reload.read_at })
      assert_nil @other.reload.read_at
      assert_equal 0, ActivityDismissal.count
      assert_equal %w[dashboard_need_you notifications_unread_count organizer_alerts], targets(stream).sort
      assert stream.at_css("turbo-stream[target=dashboard_need_you] #dashboard_need_you[data-empty]")
      get organizer_root_path
      assert_select "[data-dashboard-happened] [data-act-group]"
    end

    test "under What happened it clears every line, never an alert" do
      stream = dismiss_all("happened")

      assert(@alerts.none? { |alert| alert.reload.read_at })
      assert ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
      assert_equal %w[dashboard_happened dashboard_happened_half], targets(stream).sort
      assert stream.at_css("turbo-stream[target=dashboard_happened_half] #dashboard_happened_half[data-empty]")
      assert_empty stream.css("[data-act-group]")
      get organizer_root_path
      assert_select "[data-alert]", 2
    end

    test "with the alerts turned off it never reads a notice" do
      @user.update!(organizer_alerts: false)

      stream = dismiss_all("needs")

      assert(@alerts.none? { |alert| alert.reload.read_at })
      assert_empty targets(stream)
    end

    test "an unknown pick clears both" do
      stream = dismiss_all("hacked")

      assert(@alerts.all? { |alert| alert.reload.read_at })
      assert ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
      assert_includes targets(stream), "dashboard_happened"
      assert_includes targets(stream), "organizer_alerts"
    end

    test "the X on one alert brings Needs you's count down with it" do
      patch dismiss_notification_path(@alerts.first, alert: 1), as: :turbo_stream

      stream = Nokogiri::HTML5.fragment(response.body)
      assert_equal "1", stream.at_css("turbo-stream[target=dashboard_need_you] [data-notes-count]").text.strip
      assert_equal 1, stream.css("[data-alert]").size
    end

    test "without JavaScript it comes back to the dashboard" do
      post dismiss_all_organizer_activity_dismissals_path, params: { scope: "needs" }

      assert_redirected_to organizer_root_path
      assert(@alerts.all? { |alert| alert.reload.read_at })
    end
  end
end
