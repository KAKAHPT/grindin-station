# frozen_string_literal: true

require "test_helper"

module Organizer
  # Time given by hand from a Judge Center table (owner, 2026-12-13): the judge types the minutes beside +5 min.
  # 1 to 60 minutes are added; anything else is refused and the table keeps its time.
  class JudgeCustomTimeTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      @round = @tournament.rounds.create!(type: SwissRound, number: 1)
      @round.update!(published: true, started_at: Time.current)
      @pod = @round.pods.first
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "the typed minutes are added to the table's extra time" do
      @pod.update!(extra_time: 5)
      patch extra_time_organizer_tournament_round_pod_path(@tournament, @round, @pod),
            params: { custom: 7, back: "judge" }

      assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
      assert_equal 12, @pod.reload.extra_time
    end

    test "nothing outside 1 to 60 minutes is given" do
      ["0", "-4", "61", "abc", ""].each do |typed|
        patch extra_time_organizer_tournament_round_pod_path(@tournament, @round, @pod),
              params: { custom: typed, back: "judge" }

        assert_redirected_to organizer_tournament_judge_calls_path(@tournament)
        assert_equal I18n.t("organizer.judge_calls.custom_time_refused"), flash[:alert], typed.inspect
        assert_equal 0, @pod.reload.extra_time, typed.inspect
      end
    end

    test "the table's foot has Call, the typed time and +5 min" do
      get organizer_tournament_judge_calls_path(@tournament)

      assert_select "[data-judge-table='#{@pod.number}'] .ox-foot" do
        assert_select "[data-judge-open-call]"
        assert_select "form[data-judge-custom-time] input[type=number][name=custom][min='1'][max='60']"
        assert_select "[data-judge-add-time]"
      end
    end
  end
end
