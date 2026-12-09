# frozen_string_literal: true

require "test_helper"

module Organizer
  # The owner marks one judge of the event as head judge (judge profile, 2026-12-09), tournaments and leagues.
  class StaffHeadJudgeTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @tournament = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
      @league = LeagueBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
      @judge = users(:player_two)
      @row = EventStaff.create!(event: @tournament, user: @judge, role: "judge")
      @league_row = EventStaff.create!(event: @league, user: @judge, role: "judge")
    end

    test "the owner marks and unmarks a head judge on a tournament, audited" do
      log_in users(:organizer_user)

      patch head_judge_organizer_tournament_staff_path(@tournament, @row), params: { on: "1" }
      assert_redirected_to organizer_tournament_staff_index_path(@tournament)
      assert_predicate @row.reload, :head_judge?
      assert_equal({ "on" => true }, AuditEvent.where(action: "head_judge_marked").last.data.slice("on"))

      get organizer_tournament_staff_index_path(@tournament)
      assert_select "[data-head-judge]", text: I18n.t("organizer.staff.head_judge")

      patch head_judge_organizer_tournament_staff_path(@tournament, @row), params: { on: "0" }
      assert_not @row.reload.head_judge?
    end

    test "the owner marks a head judge on a league" do
      log_in users(:organizer_user)

      patch head_judge_staff_organizer_league_path(@league, staff_id: @league_row.id), params: { on: "1" }
      assert_redirected_to organizer_league_path(@league, tab: "staff")
      assert_predicate @league_row.reload, :head_judge?

      get organizer_league_path(@league, tab: "staff")
      assert_select "[data-head-judge]"
    end

    test "a judge of the event cannot mark one" do
      log_in @judge

      patch head_judge_organizer_tournament_staff_path(@tournament, @row), params: { on: "1" }
      assert_not @row.reload.head_judge?
      patch head_judge_staff_organizer_league_path(@league, staff_id: @league_row.id), params: { on: "1" }
      assert_not @league_row.reload.head_judge?
    end

    test "with the judges module off there is no head judge mark nor button, and marking is refused" do
      @row.update!(head_judge: true)
      Features.switch!(:judges, false)
      log_in users(:organizer_user)

      get organizer_tournament_staff_index_path(@tournament)
      assert_select "[data-head-judge]", 0
      assert_select "[data-head-judge-toggle]", 0
      get organizer_league_path(@league, tab: "staff")
      assert_select "[data-head-judge-toggle]", 0

      patch head_judge_organizer_tournament_staff_path(@tournament, @row), params: { on: "0" }
      assert_response :not_found
      assert_predicate @row.reload, :head_judge?
      patch head_judge_staff_organizer_league_path(@league, staff_id: @league_row.id), params: { on: "1" }
      assert_response :not_found
      assert_not @league_row.reload.head_judge?
    end

    private

    def log_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
