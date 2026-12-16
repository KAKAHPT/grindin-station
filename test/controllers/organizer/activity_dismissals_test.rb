# frozen_string_literal: true

require "test_helper"

module Organizer
  # What happened on the dashboard can be cleared like Needs you (owner, 2026-12-13): an X on each line and Dismiss
  # all. A line comes back when something new happens in it.
  class ActivityDismissalsTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:organizer_user)
      @user.update!(password: "password123")
      @tournament = TournamentBuilder.build(players: 6, organizer: event_organizers(:standard_organizer))
      post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
    end

    test "each line has its X, and Dismiss all is the foot of What happened's list (owner, 2026-12-16)" do
      get organizer_root_path

      line =
        css_select("[data-dashboard-happened] li").find do |li|
          li.at_css("a[href='#{organizer_tournament_path(@tournament)}']")
        end
      assert line, "the tournament's line"
      assert line.at_css("form[action='#{organizer_activity_dismissals_path}'] button[data-activity-dismiss]")
      all = dismiss_all_organizer_activity_dismissals_path
      assert_select "[data-notes-list=happened] .odt-notes-foot form[action='#{all}'] " \
                    "button[data-act-dismiss-all=happened]"
      assert_select "[data-dashboard-happened] form[action='#{all}']", count: 0
    end

    test "the X takes the line away in place" do
      key = "registered:#{@tournament.id}:0"
      line = "[data-dashboard-happened] a[data-act-group=players][href='#{organizer_tournament_path(@tournament)}']"
      get organizer_root_path
      assert_select line, 1

      post organizer_activity_dismissals_path, params: { key: key }, as: :turbo_stream

      assert_response :success
      assert_equal "text/vnd.turbo-stream.html", response.media_type
      assert_includes response.body, %(target="dashboard_happened")
      assert_includes response.body, %(target="dashboard_happened_half")
      assert ActivityDismissal.exists?(user: @user, key: key)
      get organizer_root_path
      assert_select line, 0
    end

    test "Dismiss all empties the list" do
      post dismiss_all_organizer_activity_dismissals_path, params: { scope: "happened" }, as: :turbo_stream

      assert_response :success
      get organizer_root_path
      assert_select "[data-dashboard-happened] [data-act-group]", count: 0
      assert_select "[data-dashboard-happened][data-act-none]"
    end

    test "without JavaScript it comes back to the dashboard" do
      post organizer_activity_dismissals_path, params: { key: "registered:#{@tournament.id}:0" }

      assert_redirected_to organizer_root_path
    end

    test "a key for someone else's event or of an unknown kind is refused" do
      stranger = TournamentBuilder.build(players: 2, organizer: EventOrganizer.create!(user: users(:player_two)))

      post organizer_activity_dismissals_path, params: { key: "registered:#{stranger.id}:0" }, as: :turbo_stream
      assert_response :not_found
      post organizer_activity_dismissals_path, params: { key: "hacked:#{@tournament.id}:0" }, as: :turbo_stream
      assert_response :not_found
      post organizer_activity_dismissals_path, params: { key: "all" }, as: :turbo_stream
      assert_response :not_found
      assert_equal 0, ActivityDismissal.count
    end

    test "only signed-in people with Organizer mode reach it" do
      delete session_path
      post dismiss_all_organizer_activity_dismissals_path

      assert_response :redirect
      assert_equal 0, ActivityDismissal.count
    end
  end
end
