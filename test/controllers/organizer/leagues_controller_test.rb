# frozen_string_literal: true

require "test_helper"

module Organizer
  class LeaguesControllerTest < ActionDispatch::IntegrationTest
    setup do
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "the league Settings show the country field and save it" do
      league = leagues(:standard_league)

      get edit_organizer_league_path(league)
      assert_select "select[name='league[country]'] option[value=PT]"

      patch organizer_league_path(league), params: { league: { country: "es" } }
      assert_redirected_to organizer_league_path(league)
      assert_equal "ES", league.reload.country
    end

    test "a league has a multiplayer format, cEDH unless another is picked, and never a 1v1 one" do
      league = leagues(:standard_league)
      get edit_organizer_league_path(league)
      assert_select "select[name='league[game_format]'] option", Event::POD_FORMATS.size
      assert_select "select[name='league[game_format]'] option[selected][value=commander]", text: "cEDH"

      patch organizer_league_path(league), params: { league: { game_format: "bracket_3" } }
      assert_equal "bracket_3", league.reload.play
      patch organizer_league_path(league), params: { league: { game_format: "legacy" } }
      assert_predicate league.reload, :cedh?
    end

    test "the league Settings turn the live counter off and on" do
      league = leagues(:standard_league)
      get edit_organizer_league_path(league)
      assert_select "input[type=checkbox][name='league[live_counter_enabled]'][checked]"

      patch organizer_league_path(league), params: { league: { live_counter_enabled: "0" } }
      assert_not league.reload.live_counter_enabled
    end

    test "the league Settings accept pods of three" do
      league = leagues(:standard_league)
      get edit_organizer_league_path(league)
      assert_select "input[type=checkbox][name='league[pods_of_three]']:not([checked])"

      patch organizer_league_path(league), params: { league: { pods_of_three: "1" } }
      assert league.reload.pods_of_three
    end

    test "the league form offers only the organizer's own circuits" do
      mine = Circuit.create!(name: "My circuit", event_organizer: event_organizers(:standard_organizer))
      rival = User.create!(name: "Rival", email_address: "rival-#{SecureRandom.hex(3)}@example.com",
                           password: "password123")
      theirs = Circuit.create!(name: "Their circuit", event_organizer: EventOrganizer.create!(user: rival))

      get edit_organizer_league_path(leagues(:standard_league))

      assert_select "select[name='league[circuit_id]'] option[value=?]", mine.id
      assert_select "select[name='league[circuit_id]'] option[value=?]", theirs.id, count: 0
    end
  end
end
