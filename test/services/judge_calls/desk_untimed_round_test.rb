# frozen_string_literal: true

require "test_helper"

module JudgeCalls
  # A tournament's final and a league's last cut round have no clock (`duration` nil). A table there given extra
  # time broke the whole Judge Center (nil + minutes), found by the full check of 2026-12-15.
  class DeskUntimedRoundTest < ActionDispatch::IntegrationTest
    setup do
      @t = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @t.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
      swiss = @t.rounds.create!(type: SwissRound, number: 1)
      swiss.update_columns(published: true, started_at: 1.hour.ago, finished_at: 10.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      @final = @t.rounds.create!(type: SingleEliminationRound, number: 2)
      @final.update_columns(published: true, started_at: 5.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      @t.update_columns(state: "single_elimination") # rubocop:disable Rails/SkipsModelValidations
      @pod = @final.pods.first || @final.pods.create!(number: 1)
      @pod.update_columns(extra_time: 5) # rubocop:disable Rails/SkipsModelValidations
    end

    test "a table of an untimed final with extra time has no end and the Judge Center opens" do
      assert_nil @final.duration
      assert_nil Desk.new(@t).ends_at(@pod)

      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
      get organizer_tournament_judge_calls_path(@t)
      assert_response :success
    end
  end
end
