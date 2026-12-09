# frozen_string_literal: true

require "test_helper"

module Admin
  # /admin/judges (judge profile phase 1, 2026-12-09): the site admin approves, declines and revokes the Judge badge.
  class JudgesControllerTest < ActionDispatch::IntegrationTest
    setup do
      @user = users(:player_one)
      @request_row = JudgeRequest.create!(
        user: @user, kind: "certified", programme: "judge_foundry", level: "Level 2", credential: "JF-12345",
        experience: "Judging cEDH events in Lisbon since 2023.", country: "PT", languages: "Português, English",
        accepted_conduct: true
      )
    end

    test "a non-admin gets 404" do
      sign_in @user
      get admin_judges_path
      assert_response :not_found
    end

    test "a pending request shows every answer and the person's events as judge" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                           state: :registration_open)
      EventStaff.create!(event: tournament, user: @user, role: "judge")
      sign_in users(:admin_user)

      get admin_judges_path

      assert_response :success
      row = "tr[data-judge-request='#{@request_row.id}']"
      assert_select row, text: /Player One/
      assert_select "#{row} [data-judge-events]", text: "1"
      assert_select "[data-judge-answers]", text: /Level 2.*JF-12345.*Português, English.*Judging cEDH events/m
    end

    test "filters list only their requests and q matches the name or e-mail" do
      other = JudgeRequest.create!(user: users(:player_two), kind: "community", reference: "Ana, ana@x.pt",
                                   experience: "x" * 40, country: "PT", accepted_conduct: true)
      sign_in users(:admin_user)
      patch approve_admin_judge_path(other)

      get admin_judges_path(filter: "approved")
      assert_select "tr[data-judge-request]", count: 1
      assert_select "tr[data-judge-request='#{other.id}']"

      get admin_judges_path(filter: "declined")
      assert_select "tr[data-judge-request]", count: 0

      get admin_judges_path(q: @user.email_address.upcase)
      assert_select "tr[data-judge-request='#{@request_row.id}']"
      get admin_judges_path(q: "nobody-like-this")
      assert_select "tr[data-judge-request]", count: 0
    end

    test "approve twice says it was already decided" do
      sign_in users(:admin_user)
      patch approve_admin_judge_path(@request_row)
      assert_predicate @user.reload, :judge?

      patch approve_admin_judge_path(@request_row)
      assert_equal I18n.t("admin.judges.not_pending"), flash[:alert]
    end

    test "decline needs a reason" do
      sign_in users(:admin_user)
      patch decline_admin_judge_path(@request_row), params: { reason: "" }

      assert_equal I18n.t("admin.judges.reason_needed"), flash[:alert]
      assert_predicate @request_row.reload, :pending?

      patch decline_admin_judge_path(@request_row), params: { reason: "No proof" }
      assert @request_row.reload.declined_at
    end

    test "revoke takes the badge back and the revoked filter lists it" do
      sign_in users(:admin_user)
      patch approve_admin_judge_path(@request_row)
      patch revoke_admin_judge_path(@request_row)

      assert_not @user.reload.judge?
      get admin_judges_path(filter: "revoked")
      assert_select "tr[data-judge-request='#{@request_row.id}']"
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
