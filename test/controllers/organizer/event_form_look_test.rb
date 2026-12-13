# frozen_string_literal: true

require "test_helper"

module Organizer
  # The event forms in the new look (owner, 2026-12-13): the live preview beside them is the public page in the event
  # pages' look (it showed the old one: its organizer address was not an event page), and the forms wear About's glass.
  class EventFormLookTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      post session_path,
           params: { session: { email_address: users(:organizer_user).email_address, password: "password123" } }
    end

    test "the previews wear the event pages' look" do
      [preview_organizer_tournament_path(@tournament), preview_organizer_tournaments_path,
       preview_organizer_leagues_path].each do |path|
        get path
        assert_response :success
        assert_select "body[data-look=event]", true, path
      end
    end

    test "the tournament and league forms are marked for the new look" do
      get edit_organizer_tournament_path(@tournament)
      assert_select "[data-settings][data-event-form] form"

      get new_organizer_tournament_path
      assert_select "[data-event-form] form"

      get new_organizer_league_path
      assert_select "[data-event-form] form"
    end
  end
end
