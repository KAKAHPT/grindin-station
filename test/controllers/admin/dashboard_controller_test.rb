# frozen_string_literal: true

require "test_helper"

module Admin
  class DashboardControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    test "anonymous visitors get a 404" do
      get admin_root_path

      assert_response :not_found
    end

    test "a non-admin user gets a 404" do
      sign_in users(:organizer_user)

      get admin_root_path

      assert_response :not_found
    end

    test "an admin sees the dashboard" do
      sign_in users(:admin_user)

      get admin_root_path

      assert_response :success
      assert_select "section.card h2.card-title", text: "People"
      assert_select "nav.tabs a", text: "Overview"
      assert_select "[data-admin-head] h1", text: "Overview"
      assert_select "[data-admin-head] p", text: /#{Date.current.day}/
    end

    test "the overview shows the health row of a running tournament with a late round" do
      tournament = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
      round = tournament.rounds.create!(type: "SwissRound", number: 1)
      round.update_columns(started_at: 90.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      pods = round.pods.order(:number).to_a
      pods[0].update_columns(disputed: true) # rubocop:disable Rails/SkipsModelValidations
      pods[1].update_columns(pending_result: { "winner" => 1 }, review_requested_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      tournament.judge_calls.create!(reason: "Rules question", pod: pods[2])
      sign_in users(:admin_user)

      get admin_root_path

      assert_response :success
      planned = tournament.number_of_swiss_rounds + tournament.number_of_single_elimination_rounds
      assert_select "tr[data-health='#{tournament.id}']" do
        assert_select "a[href='#{organizer_tournament_path(tournament)}']", text: tournament.name
        assert_select "td[data-col=round]", text: /1 of #{planned}/
        assert_select "td[data-col=round] [data-round-squares] i", count: planned
        assert_select "td[data-col=round] [data-round-squares] i.now", count: 1
        assert_select "td[data-col=judge_calls]", text: "1"
        assert_select "td[data-col=disputed]", text: "1"
        assert_select "td[data-col=pending]", text: "1"
        assert_select "td[data-col=review]", text: "1"
        assert_select "td[data-col=late]", text: /Late \d+ min/
      end
      assert_select "[data-health-block='#{tournament.id}']", text: /Round 1 of #{planned}.*1.*judge call/m
      assert_select "[data-admin-head] [data-head-late]", text: "1 tournament late"
    end

    test "a count of nought shows a dash, a league shows its tables being played" do
      tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
      tournament.rounds.create!(type: "SwissRound", number: 1).update_columns(started_at: 5.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
      league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      LeagueBuilder.fill_table!(league, league.event_participants.to_a)
      sign_in users(:admin_user)

      get admin_root_path

      assert_select "tr[data-health='#{tournament.id}'] td[data-col=judge_calls]", text: "–"
      assert_select "tr[data-health='#{tournament.id}'] td[data-col=late]", text: "On time"
      assert_select "tr[data-health='#{league.id}'] td[data-col=round]", text: "League · 1 table playing"
      assert_select "[data-admin-head] [data-head-late]", count: 0
    end

    test "the overview says nothing is running when no event is ongoing" do
      Tournament.ongoing.update_all(state: :finished) # rubocop:disable Rails/SkipsModelValidations
      League.ongoing.update_all(state: :finished) # rubocop:disable Rails/SkipsModelValidations
      sign_in users(:admin_user)

      get admin_root_path

      assert_select "[data-health-empty]", text: "Nothing running"
      assert_select "tr[data-health]", count: 0
    end

    test "the overview shows the counters and the people, events and errors blocks" do
      ErrorEvent.create!(fingerprint: "abc", error_class: "RuntimeError", message: "boom", source: "request")
      Audit.record("sign_in", actor: users(:admin_user))
      sign_in users(:admin_user)

      get admin_root_path

      assert_select "[data-people] [data-stat=admins]", text: User.where(admin: true).count.to_s
      assert_select "[data-people] svg.sparkline"
      assert_select "[data-events] svg.sparkline"
      assert_select "[data-errors] [data-stat=unresolved]", text: "1"
      assert_select "[data-now] [data-stat=accounts]", text: User.count.to_s
      assert_select "[data-now] [data-stat=errors_open].text-danger", text: "1"
      assert_select "[data-now] [data-stat=requests]", count: 0
      assert_select "[data-errors] [data-errors-open]", text: "1 to resolve"
      assert_select "[data-events] [data-events-states]"
      assert_select "[data-recent-audit]", count: 0
      assert_select "nav.tabs.tabs-pages"
      assert_select "a[href='#{admin_errors_path}']"
    end

    test "a phone's coming-up block says the players in words" do
      sign_in users(:admin_user)

      get admin_root_path

      assert_select "[data-upcoming-block] [data-upcoming-players]", minimum: 1 do |cells|
        cells.each { |cell| assert_match(%r{\A\d+( / \d+)? players?\z}, cell.text.squish) }
      end
    end

    test "with no errors to resolve the errors card says all is clear" do
      sign_in users(:admin_user)

      get admin_root_path

      assert_select "[data-errors] [data-errors-clear]", text: "All clear"
      assert_select "[data-now] [data-stat=errors_open].text-ok", text: "0"
    end

    test "the request context is recorded in Current" do
      sign_in users(:admin_user)
      seen = nil
      Admin::DashboardController.class_eval do
        alias_method :original_show, :show
        define_method(:show) do
          seen = [Current.ip_address, Current.request_id]
          head :ok
        end
      end

      begin
        get admin_root_path, headers: { "X-Request-Id" => "req-123" }
      ensure
        Admin::DashboardController.class_eval do
          alias_method :show, :original_show
          remove_method :original_show
        end
      end

      assert_equal "req-123", seen.last
      assert_predicate seen.first, :present?
    end

    private

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
