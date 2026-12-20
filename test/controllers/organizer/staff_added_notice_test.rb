# frozen_string_literal: true

require "test_helper"

module Organizer
  # A person put on an event's Staff hears it under the bell (owner, 2026-12-20): an organizer account on the Staff
  # shows as a partner of the event's circuit, so nobody is listed without knowing.
  class StaffAddedNoticeTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @helper = users(:player_one)
      post session_path,
           params: { session: { email_address: @organizer.user.email_address, password: "password123" } }
    end

    test "adding someone to a tournament's Staff rings their bell" do
      tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)

      assert_difference -> { @helper.notifications.where(kind: "staff_added").count }, 1 do
        post organizer_tournament_staff_index_path(tournament),
             params: { event_staff: { email_address: @helper.email_address, role: "organizer" } }
      end
      assert_equal tournament.event_staff.find_by!(user: @helper),
                   @helper.notifications.find_by!(kind: "staff_added").subject
    end

    test "adding someone to a league's Staff rings their bell too" do
      league = LeagueBuilder.build(players: 4, organizer: @organizer)

      assert_difference -> { @helper.notifications.where(kind: "staff_added").count }, 1 do
        post staff_organizer_league_path(league),
             params: { event_staff: { email_address: @helper.email_address, role: "judge" } }
      end
    end

    test "a refused add rings nobody" do
      tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
      EventStaff.create!(event: tournament, user: @helper, role: "judge")

      assert_no_difference -> { Notification.where(kind: "staff_added").count } do
        post organizer_tournament_staff_index_path(tournament),
             params: { event_staff: { email_address: @helper.email_address, role: "judge" } }
      end
    end
  end
end
