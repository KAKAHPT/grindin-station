# frozen_string_literal: true

require "test_helper"

module Organizer
  # The Add player and Add infraction dialogs opened as a page (a typed or reloaded URL, a link opened in a new tab)
  # were the bare "modal" fragment: no <head>, no stylesheet, no JavaScript, so the tabs were dead (found on staging,
  # 2026-12-06). Outside the modal frame they are a whole page; inside it they stay the fragment.
  class ModalDirectPageTest < ActionDispatch::IntegrationTest
    setup do
      @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      @participant = @tournament.event_participants.first
      post session_path, params: { session: { email_address: users(:organizer_user).email_address,
                                              password: "password123" } }
    end

    test "the dialogs opened directly are whole pages with the stylesheet" do
      paths.each do |path|
        get path

        assert_response :success, path
        assert_select "head link[rel=stylesheet]", { minimum: 1 }, path
        assert_select "turbo-frame#modal [data-modal-card]", 0
      end
    end

    test "inside the modal frame they stay the dialog fragment" do
      paths.each do |path|
        get path, headers: { "Turbo-Frame" => "modal" }

        assert_response :success, path
        assert_select "turbo-frame#modal [data-modal-card]", 1
      end
    end

    private

    def paths
      [new_organizer_tournament_event_participant_path(@tournament),
       organizer_tournament_event_participants_path(@tournament),
       new_organizer_tournament_infraction_path(@tournament, player_id: @participant.player_id),
       organizer_tournament_event_participant_infractions_path(@tournament, @participant)]
    end
  end
end
