# frozen_string_literal: true

require "test_helper"

module Organizer
  # The judge's stopwatch at the table, and its time given to the table as extra time.
  class JudgeCenterTimerTest < ActionDispatch::IntegrationTest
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

    test "resolving with stopwatch time not given asks first, and can give the time on the way out" do
      sign_in_as("judge")
      patch acknowledge_organizer_tournament_judge_call_path(@tournament, @call)
      # Since 2026-12-14 Resolved asks at any table (judge_resolve_extra_time_test); the stopwatch adds its minutes.
      get organizer_tournament_judge_calls_path(@tournament)
      assert_select "[data-judge-resolve-dialog] [data-judge-resolve-give]", count: 0

      patch timer_organizer_tournament_judge_call_path(@tournament, @call)
      get organizer_tournament_judge_calls_path(@tournament)
      assert_select "button[data-judge-resolve-ask]"
      assert_select "[data-judge-resolve-dialog]" do
        assert_select "[data-judge-resolve-give]"
        assert_select "[data-judge-resolve-keep]"
      end

      travel 2.minutes + 5.seconds do
        patch close_organizer_tournament_judge_call_path(@tournament, @call), params: { give_time: 1 }
      end
      assert_predicate @call.reload, :closed?
      assert_equal 3, @call.time_given
      assert_equal 3, @pod.reload.extra_time
    end

    test "resolving a call stops a running stopwatch" do
      @call.acknowledge!(by: @users["judge"])
      @call.start_timer!
      @call.close!(by: @users["judge"])

      assert_predicate @call.reload, :timer_stopped?
    end

    private

    def sign_in_as(role)
      user = @users.fetch(role)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
