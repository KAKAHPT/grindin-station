# frozen_string_literal: true

require "test_helper"

module Organizer
  # Time given to one table: Add time opens a menu with 2 minutes, 5 minutes and a field for any other.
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

    test "a Judge Center table and a table of the round page have the same menu, each coming back to its page" do
      round_page = organizer_tournament_round_path(@tournament, @round)
      { organizer_tournament_judge_calls_path(@tournament) => "[data-judge-table='#{@pod.number}']",
        round_page => "#pod_#{@pod.id}" }.each do |page, table|
        get page
        assert_select "#{table} .ox-foot details[data-time-menu]", 1 do
          assert_select "summary", I18n.t("organizer.time_menu.open")
          assert_select "[data-give-time='2'] input[name=custom][value='2']", 1
          assert_select "[data-give-time='5'] input[name=custom][value='5']", 1
          assert_select "form[data-custom-time] input[type=number][name=custom][min='1'][max='60'][required]", 1
        end
        assert_select "#{table} [data-time-menu] input[name=back][value=judge]", page == round_page ? 0 : 3
      end
      patch extra_time_organizer_tournament_round_pod_path(@tournament, @round, @pod), params: { custom: "2" }
      assert_redirected_to round_page
      assert_equal 2, @pod.reload.extra_time
    end

    test "a closed round has no menu" do
      @round.update!(finished_at: Time.current)
      get organizer_tournament_round_path(@tournament, @round)
      assert_select "[data-time-menu]", 0
    end
  end
end
