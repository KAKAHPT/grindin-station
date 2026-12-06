# frozen_string_literal: true

require "test_helper"

module Organizer
  class EventMessagesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @player = @tournament.event_participants.first.player.user
      @player.update!(password: "password123")
    end

    test "the organizer sends a message to all the players of a tournament" do
      sign_in users(:organizer_user)
      assert_difference -> { Notification.where(kind: "event_message").count }, 4 do
        post organizer_tournament_messages_path(@tournament),
             params: { message: { body: "Lunch break from 13:00 to 14:00." } }
      end
      assert_redirected_to organizer_tournament_path(@tournament)
      assert_equal I18n.t("flash.notice.event_message_sent", count: 4), flash[:notice]

      sign_in @player
      get notifications_path
      assert_select "[data-notification]", text: /#{Regexp.escape(@tournament.name)}: Lunch break from 13:00 to 14:00\./
      assert_select "[data-notification-icon=message]"
      assert_select "a[href=?]", play_event_path(@tournament.slug)
    end

    test "a league's players get the organizer's message too" do
      league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
      sign_in users(:organizer_user)
      assert_difference -> { Notification.where(kind: "event_message").count }, 5 do
        post organizer_league_messages_path(league), params: { message: { body: "Report your games" } }
      end
      assert_equal league, EventMessage.last.event
    end

    test "an empty message is refused" do
      sign_in users(:organizer_user)
      assert_no_difference -> { EventMessage.count } do
        post organizer_tournament_messages_path(@tournament), params: { message: { body: " " } }
      end
      assert_equal I18n.t("flash.alert.event_message_invalid", max: 300), flash[:alert]
    end

    test "a player or a scorekeeper cannot message the players" do
      sign_in @player
      assert_no_difference -> { EventMessage.count } do
        post organizer_tournament_messages_path(@tournament), params: { message: { body: "Hi" } }
      end
      assert_not_equal I18n.t("flash.notice.event_message_sent", count: 4), flash[:notice]

      @tournament.event_staff.create!(user: @player, role: "scorekeeper")
      assert_no_difference -> { EventMessage.count } do
        post organizer_tournament_messages_path(@tournament), params: { message: { body: "Hi" } }
      end
    end

    test "the roster, the league's Players tab and the Judge Center offer Message players" do
      sign_in users(:organizer_user)
      get organizer_tournament_event_participants_path(@tournament, layout: "application")
      assert_select "[data-message-players] form[action=?]", organizer_tournament_messages_path(@tournament)
      assert_select "[data-message-preset]", count: 6
      get organizer_tournament_judge_calls_path(@tournament)
      assert_select "[data-message-players]"

      league = LeagueBuilder.build(players: 5, organizer: users(:organizer_user).event_organizer)
      get organizer_league_path(league, tab: "players")
      assert_select "[data-message-players] form[action=?]", organizer_league_messages_path(league)
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
    test "asked by the dialog (a turbo stream) it answers in place and updates the sender's own bell" do
      sign_in users(:organizer_user)
      post organizer_tournament_messages_path(@tournament), params: { message: { body: "Hello" } }, as: :turbo_stream
      assert_response :success
      assert_equal "text/vnd.turbo-stream.html", response.media_type
      assert_includes response.body, I18n.t("flash.notice.event_message_sent", count: 4)
      assert_includes response.body, "notifications_unread_count"

      post organizer_tournament_messages_path(@tournament), params: { message: { body: " " } }, as: :turbo_stream
      assert_response :unprocessable_content
      assert_includes response.body, I18n.t("flash.alert.event_message_invalid", max: 300)
    end
  end
end
