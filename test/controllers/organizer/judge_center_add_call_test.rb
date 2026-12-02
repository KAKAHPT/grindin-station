# frozen_string_literal: true

require "test_helper"

module Organizer
  # Add call: a judge opens the call of a table that called without pressing the button.
  class JudgeCenterAddCallTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.first
      @users = { "organizer" => users(:organizer_user) }
      %w[judge scorekeeper].each do |role|
        user = User.create!(name: role.capitalize, email_address: "#{role}-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
        EventStaff.create!(event: @tournament, user: user, role: role)
        @users[role] = user
      end
      @call = JudgeCalls::Open.call(event: @tournament, pod: @pod, participant: @pod.event_participants.first,
                                    reason: "Stack question")
    end

    test "a judge opens a call for a table that did not press the button, waiting or given to a judge" do
      @round.update!(published: true, started_at: Time.current)
      quiet, other = @round.pods.where.not(id: @pod.id).first(2)
      sign_in_as("judge")
      get organizer_tournament_judge_calls_path(@tournament)
      assert_select "[data-judge-add-call] select[name=pod_id] option", count: @round.pods.count - 1
      assert_select "[data-judge-table] [data-judge-open-call]", count: @round.pods.count - 1

      assert_no_difference -> { @users["judge"].notifications.count } do
        assert_difference -> { @users["organizer"].notifications.count }, 1 do
          post organizer_tournament_judge_calls_path(@tournament), params: { pod_id: quiet.id }
        end
      end
      assert_predicate JudgeCall.find_by!(pod: quiet), :open?
      follow_redirect!
      assert_select "[data-judge-call=open]", count: 2

      post organizer_tournament_judge_calls_path(@tournament),
           params: { pod_id: other.id, user_id: @users["organizer"].id }
      assert_equal @users["organizer"], JudgeCall.find_by!(pod: other).acknowledged_by
    end

    test "a call cannot be opened for a table of another event" do
      foreign = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      pod = foreign.rounds.create!(type: SwissRound, number: 1).pods.first
      sign_in_as("judge")
      post organizer_tournament_judge_calls_path(@tournament), params: { pod_id: pod.id }

      assert_response :not_found
      assert_not JudgeCall.exists?(pod: pod)
    end

    private

    def sign_in_as(role)
      user = @users.fetch(role)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
