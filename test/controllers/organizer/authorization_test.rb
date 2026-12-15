# frozen_string_literal: true

require "test_helper"

module Organizer
  class AuthorizationTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    ROLES = %w[organizer judge scorekeeper].freeze

    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @participant = @tournament.event_participants.first
      @users = { "organizer" => users(:organizer_user) }
      %w[judge scorekeeper].each do |role|
        user = User.create!(name: role.capitalize, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
        EventStaff.create!(event: @tournament, user: user, role: role)
        @users[role] = user
      end
    end

    test "the rounds page is open to every role" do
      expected = { "organizer" => 200, "judge" => 200, "scorekeeper" => 200 }
      assert_matrix(expected) { get organizer_tournament_round_path(@tournament, @round) }
    end

    test "publishing, starting and closing a round is open to every working role" do
      ROLES.each do |role|
        @round.update!(published: false)
        sign_in_as(role)
        patch organizer_tournament_round_path(@tournament, @round), params: { round: { action: "publish" } }

        assert_redirected_to organizer_tournament_round_path(@tournament, @round), role
        assert @round.reload.published?, role
      end
    end

    test "editing the tournament is for the organizer only" do
      expected = { "organizer" => 200, "judge" => 302, "scorekeeper" => 302 }
      assert_matrix(expected) { get edit_organizer_tournament_path(@tournament) }
    end

    test "check-in is open to every working role" do
      ROLES.each do |role|
        @participant.update!(checked_in: false)
        sign_in_as(role)
        patch organizer_tournament_event_participant_path(@participant.event, @participant),
              params: { event_participant: { checked_in: true } }

        assert @participant.reload.checked_in?, role
      end
    end

    test "a scorekeeper sees the player list without drop, add or infraction buttons" do
      sign_in_as("scorekeeper")
      get organizer_tournament_event_participants_path(@tournament, layout: "application")

      assert_response :success
      assert_includes response.body, "Check-in"
      assert_select "a[href^=?]", new_organizer_tournament_infraction_path(@tournament), count: 0
      assert_not_includes response.body, "Add player"
    end

    test "a scorekeeper can only change check-in and paid" do
      sign_in_as("scorekeeper")
      patch organizer_tournament_event_participant_path(@tournament, @participant),
            params: { event_participant: { paid: true, dropped: true } }

      @participant.reload
      assert @participant.paid?
      assert_not @participant.dropped?
    end

    test "the staff page is for the owner only" do
      expected = { "organizer" => 200, "judge" => 302, "scorekeeper" => 302 }
      assert_matrix(expected) { get organizer_tournament_staff_index_path(@tournament) }
    end

    test "a user with no role on the event is turned away" do
      sign_in_as_user(users(:player_one))
      get organizer_tournament_round_path(@tournament, @round)
      assert_response :redirect

      get organizer_root_path
      assert_redirected_to root_url
    end

    test "staff see the events they work on in the organizer index" do
      sign_in_as("judge")
      get organizer_root_path
      assert_response :success
      assert_includes response.body, @tournament.name

      get organizer_tournament_path(@tournament)
      assert_response :success
    end

    test "every role can open result entry" do
      pod = @round.pods.first
      expected = { "organizer" => 200, "judge" => 200, "scorekeeper" => 200 }
      assert_matrix(expected) { get new_organizer_tournament_round_pod_result_path(@tournament, @round, pod) }
    end

    test "result entry is titled by the table and opens on Win" do
      pod = @round.pods.first
      sign_in_as("organizer")

      get new_organizer_tournament_round_pod_result_path(@tournament, @round, pod)

      assert_select "body", text: /Result for table #{pod.number}/
      assert_select "select[name='result[type]'] option[selected]", text: "Win"
    end

    private

    def assert_matrix(expected)
      actual =
        ROLES.index_with do |role|
          sign_in_as(role)
          yield
          response.status
        end
      assert_equal expected, actual
    end

    def sign_in_as(role)
      sign_in_as_user(@users.fetch(role))
    end

    def sign_in_as_user(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
