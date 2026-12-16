# frozen_string_literal: true

require "test_helper"

module Organizer
  # Owner, 2026-12-16: the activity's titles go (Activity, Needs you, What happened). Without them two Dismiss all
  # buttons could not tell which part each one clears, so there is one, beside the Filter, and it clears what the
  # filter shows: everything on All, the alerts on Needs you, that kind's lines on a kind of What happened. The Need you
  # figure follows every change, since the alerts' own count went with their title.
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

    test "the activity has no titles and one Dismiss all, next to the Filter" do
      get organizer_root_path

      assert_select ".od3-act[aria-label=?]", "Activity"
      assert_select ".od3-act h2", count: 0
      assert_select ".od3-act [data-alerts-count]", count: 0
      assert_select ".od3-act button", text: "Dismiss all", count: 1
      assert_select ".od3-act-head form[action=?]", dismiss_all_organizer_activity_dismissals_path do
        assert_select "input[type=hidden][name=scope][value=all]"
        assert_select "button[data-act-dismiss-all]"
      end
      assert_select ".od3-act-head a[data-alerts-see-all][href=?]", notifications_path
      assert_select "[data-counter=need_you] b", text: "2"
    end

    test "on All it clears the alerts and What happened, and redraws them in place with the Need you figure" do
      stream = dismiss_all("all")

      assert(@alerts.all? { |alert| alert.reload.read_at })
      assert_nil @other.reload.read_at
      assert ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
      assert_equal %w[organizer_alerts dashboard_need_you notifications_unread_count dashboard_happened].sort,
                   targets(stream).sort
      assert_equal "0", stream.at_css("turbo-stream[target=dashboard_need_you] [data-counter=need_you] b").text.strip
      assert_empty stream.css("[data-alert]")
      assert_empty stream.css("[data-act-group]")
    end

    test "on Needs you it clears only the alerts" do
      dismiss_all("needs")

      assert(@alerts.all? { |alert| alert.reload.read_at })
      assert_equal 0, ActivityDismissal.count
      get organizer_root_path
      assert_select "[data-dashboard-happened] [data-act-group]"
    end

    test "on a kind of What happened it clears only that kind's lines" do
      get organizer_root_path
      assert_select "[data-act-group=players]"
      assert_select "[data-act-group=rounds]"

      stream = dismiss_all("players")

      assert_equal %w[dashboard_happened], targets(stream)
      assert(@alerts.none? { |alert| alert.reload.read_at })
      assert_not ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
      get organizer_root_path
      assert_select "[data-act-group=players]", count: 0
      assert_select "[data-act-group=rounds]"
      assert_select "[data-alert]", 2
    end

    test "with the alerts turned off it never reads a notice" do
      @user.update!(organizer_alerts: false)

      stream = dismiss_all("all")

      assert(@alerts.none? { |alert| alert.reload.read_at })
      assert ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
      assert_equal %w[dashboard_happened], targets(stream)
    end

    test "an unknown pick clears like All" do
      dismiss_all("hacked")

      assert(@alerts.all? { |alert| alert.reload.read_at })
      assert ActivityDismissal.exists?(user: @user, key: ActivityDismissal::ALL)
    end

    test "the X on one alert brings the Need you figure down with it" do
      patch dismiss_notification_path(@alerts.first, alert: 1), as: :turbo_stream

      stream = Nokogiri::HTML5.fragment(response.body)
      assert_equal "1", stream.at_css("turbo-stream[target=dashboard_need_you] [data-counter=need_you] b").text.strip
      assert_equal 1, stream.css("[data-alert]").size
    end

    test "without JavaScript it comes back to the dashboard" do
      post dismiss_all_organizer_activity_dismissals_path, params: { scope: "all" }

      assert_redirected_to organizer_root_path
      assert(@alerts.all? { |alert| alert.reload.read_at })
    end
  end
end
