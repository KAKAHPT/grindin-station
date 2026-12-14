# frozen_string_literal: true

require "test_helper"

module Organizer
  # Resolved always asks whether the table gets extra time (owner, 2026-12-14, option A): before, it asked only when
  # the judge had used the stopwatch, and otherwise closed the call at once. The judge picks +1, +2, +3, +5, types
  # other minutes, or resolves without extra time; the stopwatch's time, when measured, comes first.
  class JudgeResolveExtraTimeTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @pod = @round.pods.first
      @pod.update!(extra_time: 2)
      @judge = User.create!(name: "Judge", email_address: "judge-#{SecureRandom.hex(3)}@example.com",
                            password: "password123")
      EventStaff.create!(event: @tournament, user: @judge, role: "judge")
      @call = JudgeCalls::Open.call(event: @tournament, pod: @pod, reason: "Stack question")
      post session_path, params: { session: { email_address: @judge.email_address, password: "password123" } }
      patch acknowledge_organizer_tournament_judge_call_path(@tournament, @call)
    end

    test "without the stopwatch, Resolved asks with quick minutes, other minutes and no extra time" do
      get organizer_tournament_judge_calls_path(@tournament)

      assert_select "button[data-judge-resolve-ask]"
      assert_select "[data-judge-resolve-dialog]" do
        assert_select "[data-judge-resolve-give]", count: 0
        assert_select "[data-judge-resolve-minutes]", 4
        %w[1 2 3 5].each { |minutes| assert_select "[data-judge-resolve-minutes='#{minutes}']" }
        assert_select "form[data-judge-resolve-custom] input[name=minutes][min='1'][max='60']"
        assert_select "[data-judge-resolve-keep]"
      end
    end

    test "a quick pick adds those minutes to the table and resolves" do
      patch close_organizer_tournament_judge_call_path(@tournament, @call), params: { minutes: 3 }

      assert_predicate @call.reload, :closed?
      assert_equal 3, @call.time_given
      assert_equal 5, @pod.reload.extra_time
    end

    test "No extra time resolves and leaves the table's time alone" do
      patch close_organizer_tournament_judge_call_path(@tournament, @call)

      assert_predicate @call.reload, :closed?
      assert_nil @call.time_given
      assert_equal 2, @pod.reload.extra_time
    end

    test "minutes outside 1 to 60 are refused and the call stays open" do
      ["0", "61", "-5", "abc"].each do |minutes|
        patch close_organizer_tournament_judge_call_path(@tournament, @call), params: { minutes: minutes }

        assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
        assert_equal "acknowledged", @call.reload.status, minutes
        assert_equal 2, @pod.reload.extra_time, minutes
      end
    end

    test "with the stopwatch stopped, its minutes come first, and the quick picks stay" do
      patch timer_organizer_tournament_judge_call_path(@tournament, @call)
      travel 3.minutes + 20.seconds do
        patch timer_organizer_tournament_judge_call_path(@tournament, @call)
        get organizer_tournament_judge_calls_path(@tournament)

        assert_select "[data-judge-resolve-dialog]" do
          assert_select "[data-judge-resolve-give]", text: /4/
          assert_select "[data-judge-resolve-minutes]", 4
        end
      end
    end

    test "a call without a table closes at once, as before" do
      call = JudgeCalls::Open.call(event: @tournament, reason: "Floor question")
      patch acknowledge_organizer_tournament_judge_call_path(@tournament, call)
      get organizer_tournament_judge_calls_path(@tournament)

      assert_select "##{ActionView::RecordIdentifier.dom_id(call)} button[data-judge-resolve-ask]", count: 0
      assert_select "##{ActionView::RecordIdentifier.dom_id(call)} [data-judge-resolve]"
    end
  end
end
