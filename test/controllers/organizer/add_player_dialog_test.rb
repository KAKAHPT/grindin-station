# frozen_string_literal: true

require "test_helper"

module Organizer
  # Small rules of the Add player dialog found while adding players on staging (2026-12-06).
  class AddPlayerDialogTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                            state: :registration_open)
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    test "the by e-mail tab without an e-mail adds nobody (it was saved as a guest called Manual player N)" do
      assert_no_difference -> { @tournament.event_participants.count } do
        post organizer_tournament_event_participants_path(@tournament),
             params: { mode: "email", event_participant: { player_email: "", player_name: "", accepted_terms: "1" } }
      end

      assert_response :unprocessable_entity
      assert_select "[data-errors]", text: /e-mail/
    end

    test "the rules box of the Add player dialog is required and Log out posts to /session" do
      get new_organizer_tournament_event_participant_path(@tournament)

      assert_select "input[type=checkbox][name='event_participant[accepted_terms]'][required]"
      assert_select "a.topbar-me-out[href=?]", session_path
    end
  end
end
