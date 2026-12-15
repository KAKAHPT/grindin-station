# frozen_string_literal: true

require "test_helper"

module Organizer
  # The penalty form, a player's penalties and the staff decklist window opened from a league: their way back
  # pointed at the tournament roster's address, which a league does not have (404), and their words were English
  # in every language (full check, 2026-12-15).
  class LeagueStaffWindowsTest < ActionDispatch::IntegrationTest
    setup do
      @league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @participant = @league.event_participants.first
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "the league's penalty form, penalties and decklist lead back to the league's players" do
      back = organizer_league_path(@league, tab: "players")

      get new_organizer_league_infraction_path(@league, player_id: @participant.player_id, layout: "modal_page")
      assert_response :success
      assert_select "a[href=?]", back, text: I18n.t("common.cancel")
      assert_select "button[type=submit]", text: I18n.t("organizer.infractions.record")

      Infraction.create!(event: @league, player: @participant.player, description: "x")
      get organizer_league_event_participant_infractions_path(@league, @participant)
      assert_response :success
      assert_select "a[href=?]", back

      get organizer_league_decklist_path(@league, @participant)
      assert_response :success
      assert_select "a[href=?]", back

      assert_select "a[href*='/leagues/#{@league.id}/event_participants']", count: 0
    end

    test "a tournament's penalty form still leads back to its roster, in Portuguese too" do
      tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      player = tournament.event_participants.first

      get new_organizer_tournament_infraction_path(tournament, player_id: player.player_id, locale: "pt")
      assert_select "a[href=?]", organizer_tournament_event_participants_path(tournament, layout: "application"),
                    text: I18n.t("common.cancel", locale: :pt)
      assert_select "button[type=submit]", text: I18n.t("organizer.infractions.record", locale: :pt)
    end
  end
end
