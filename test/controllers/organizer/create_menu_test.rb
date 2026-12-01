# frozen_string_literal: true

require "test_helper"

module Organizer
  # One Create menu (tournament, league, circuit) on every list of Organizer mode, whichever one the organizer
  # lands on; a paused module leaves its line out.
  class CreateMenuTest < ActionDispatch::IntegrationTest
    setup do
      organizer = users(:organizer_user)
      post session_path, params: { session: { email_address: organizer.email_address, password: "password123" } }
    end

    teardown { Features.settings = nil }

    test "tournaments, leagues and circuits lists all offer the three kinds of event" do
      [organizer_tournaments_path, organizer_leagues_path, organizer_circuits_path].each do |list|
        get list
        assert_response :success
        assert_select "[data-create-menu]", 1, "one Create menu on #{list}"
        assert_select "[data-create-menu] a[href=?]", new_organizer_tournament_path
        assert_select "[data-create-menu] a[href=?]", new_organizer_league_path
        assert_select "[data-create-menu] a[href=?]", new_organizer_circuit_path
      end
    end

    test "a paused module leaves its line out of the menu" do
      Features.settings = Features::NAMES.index_with(true).merge(circuits: false)
      get organizer_leagues_path
      assert_select "[data-create-menu] a[href=?]", new_organizer_tournament_path
      assert_select "[data-create-menu] a[href=?]", new_organizer_league_path
      assert_select "[data-create-menu] a[href=?]", new_organizer_circuit_path, count: 0
    end
  end
end
