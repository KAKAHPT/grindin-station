# frozen_string_literal: true

require "test_helper"

module Organizer
  # The Final section of the organizer's circuit page (2026-12-17): the seats from the standings, Invite N,
  # Take out and Put back.
  class CircuitFinalsControllerTest < ActionDispatch::IntegrationTest
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @final = tournament("The Final", :registration_open)
      @circuit.update!(ending: "final", final_event: @final, final_spots: 3)
      @players = %i[player_one player_two player_three player_four].map { |key| players(key) }
      @players.each_with_index do |player, index|
        CircuitStanding.create!(circuit: @circuit, player: player, points: 400 - (index * 100))
      end
      sign_in users(:organizer_user)
    end

    def tournament(name, state, circuit: nil)
      event = Tournament.create!(name: name, event_organizer: @organizer, circuit: circuit, state: :registration_open,
                                 start_time: 30.days.from_now, end_time: 30.days.from_now + 8.hours)
      event.update_columns(state: Tournament.states.fetch(state.to_s)) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    def sign_in(user)
      post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end

    def back = organizer_circuit_path(@circuit, tab: "final", anchor: "circuit-final")

    test "a circuit ending by its standings has no Final section" do
      @circuit.update!(ending: "standings", final_event: nil, final_spots: nil)

      get organizer_circuit_path(@circuit)

      assert_response :success
      assert_select "[data-circuit-final-section]", 0
      assert_select "nav.co-jump a[href='#circuit-final']", 0
    end

    test "before the events are over the list is provisional and nobody can be invited" do
      tournament("Coming", :registration_open, circuit: @circuit)

      get organizer_circuit_path(@circuit)

      assert_select "nav.co-jump a[href='#circuit-final']", 1
      assert_select "section#circuit-final[data-circuit-final-section]" do
        assert_select "[data-final-head] a[href='#{organizer_tournament_path(@final)}']", text: "The Final"
        assert_select "[data-final-provisional]", text: /1/
        assert_select "[data-final-seat]", 3
        assert_select "[data-final-seat][data-state=to_invite]", 3
        assert_select "[data-final-invite]", 0
      end
    end

    test "once every event is over Invite N invites the seats" do
      tournament("Played", :finished, circuit: @circuit)

      get organizer_circuit_path(@circuit)
      assert_select "[data-final-provisional]", 0
      assert_select "form[action='#{organizer_circuit_final_invitations_path(@circuit)}'] [data-final-invite]",
                    text: /3/

      post organizer_circuit_final_invitations_path(@circuit)

      assert_redirected_to back
      assert_equal 3, @final.event_invitations.count
      follow_redirect!
      assert_select "[data-final-seat][data-state=invited]", 3
      assert_select "[data-final-invite]", 0
    end

    test "a refusal comes back as the page's alert" do
      tournament("Coming", :registration_open, circuit: @circuit)

      post organizer_circuit_final_invitations_path(@circuit)

      assert_redirected_to back
      assert_equal I18n.t("organizer.circuits.final.refused.not_ready"), flash[:alert]
    end

    test "Take out and Put back from the list" do
      tournament("Played", :finished, circuit: @circuit)

      post organizer_circuit_final_removals_path(@circuit), params: { player_id: @players[1].id }

      assert_redirected_to back
      follow_redirect!
      assert_select "[data-final-seat]", 3
      assert_select "[data-final-out][data-state=removed]", 1
      put_back = organizer_circuit_final_removal_path(@circuit, @players[1].id)
      assert_select "[data-final-out] form[action='#{put_back}'] [data-final-put-back]"

      delete organizer_circuit_final_removal_path(@circuit, @players[1].id)

      assert_redirected_to back
      assert_empty @circuit.final_removals
    end

    test "a registered seat has no Take out" do
      EventParticipant.create!(event: @final, player: @players[0], accepted_terms: true)

      get organizer_circuit_path(@circuit)

      assert_select "[data-final-seat][data-state=registered]", 1
      assert_select "[data-final-seat][data-state=registered] [data-final-remove]", 0
      assert_select "[data-final-seat][data-state=to_invite] [data-final-remove]", 2
    end

    test "the final's room under the places is warned" do
      @final.update!(maximum_participants: 2)

      get organizer_circuit_path(@circuit)

      assert_select "[data-final-room]", text: /2/
    end

    test "another organizer's circuit is not theirs to change" do
      sign_in users(:player_two)
      EventOrganizer.create!(user: users(:player_two))

      post organizer_circuit_final_invitations_path(@circuit)

      assert_redirected_to organizer_circuits_path
      assert_empty @final.event_invitations
    end
  end
end
