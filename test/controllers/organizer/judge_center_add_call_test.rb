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

    test "the judge times the visit to the table and gives that time to the table, once" do
      sign_in_as("judge")
      patch timer_organizer_tournament_judge_call_path(@tournament, @call)
      assert_nil @call.reload.timer_started_at, "the stopwatch needs a judge on the call"

      patch acknowledge_organizer_tournament_judge_call_path(@tournament, @call)
      patch timer_organizer_tournament_judge_call_path(@tournament, @call)
      assert_predicate @call.reload, :timer_running?
      get organizer_tournament_judge_calls_path(@tournament)
      assert_select "[data-judge-timer=running] [data-judge-timer-stop]"

      travel 3.minutes + 20.seconds do
        patch timer_organizer_tournament_judge_call_path(@tournament, @call)
        assert_equal 4, @call.reload.timer_minutes
        get organizer_tournament_judge_calls_path(@tournament)
        assert_select "[data-judge-timer=stopped] [data-judge-give-time]", text: /4/

        2.times { patch give_time_organizer_tournament_judge_call_path(@tournament, @call) }
        assert_equal 4, @pod.reload.extra_time
        assert_equal 4, @call.reload.time_given
      end
    end

    test "resolving a call stops a running stopwatch" do
      @call.acknowledge!(by: @users["judge"])
      @call.start_timer!
      @call.close!(by: @users["judge"])

      assert_predicate @call.reload, :timer_stopped?
    end

    test "tables on extra time are listed, and one whose time is up is flagged" do
      @round.update!(published: true, started_at: Time.current)
      late, fine = @round.pods.where.not(id: @pod.id).first(2)
      late.update!(extra_time: 5)
      fine.update!(extra_time: 15)
      sign_in_as("judge")

      travel @round.duration + 6.minutes do
        get organizer_tournament_judge_calls_path(@tournament)

        assert_select "[data-judge-extra-list] [data-judge-extra-row]", count: 2
        assert_select "[data-judge-extra-row='#{late.number}'][data-over=true]", text: /Time up/
        assert_select "[data-judge-extra-row='#{fine.number}'][data-over=false]"
        assert_select "[data-judge-time-up='#{late.number}'][data-over=true]", text: /Table #{late.number}/
        assert_select "[data-judge-time-up='#{fine.number}'][data-over=false]"
      end
    end

    test "with the Judge Center off, players get no button and judges only see the calls" do
      @round.update!(published: true, started_at: Time.current)
      @tournament.update!(judge_center_enabled: false)
      quiet = @round.pods.where.not(id: @pod.id).first
      sign_in_as("judge")
      get organizer_tournament_judge_calls_path(@tournament)

      assert_response :success
      assert_select "[data-judge-center-off]"
      assert_select "[data-judge-call=open]", count: 1
      assert_select "[data-judge-add-call], [data-judge-tables] [data-judge-table], [data-judges]", count: 0

      post organizer_tournament_judge_calls_path(@tournament), params: { pod_id: quiet.id }
      assert_equal I18n.t("flash.alert.judge_center_off"), flash[:alert]
      assert_not JudgeCall.exists?(pod: quiet)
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
