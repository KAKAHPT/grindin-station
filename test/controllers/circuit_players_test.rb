# frozen_string_literal: true

require "test_helper"

# Clicking a player in a circuit's standings opens a side panel: their events in the circuit, the points each paid,
# which ones count (the best X) and a way to their profile.
class CircuitPlayersTest < ActionDispatch::IntegrationTest
  FRAME = { "Turbo-Frame" => "circuit_player" }.freeze

  setup do
    @circuit = circuits(:standard_circuit)
    @player = players(:player_one)
    # Default rules: Bronze pays 1000 to the 1st and 50 to the 2nd-4th; the best 3 results count.
    [1, 2, 2, 2].each_with_index { |position, index| finished("Stage #{index + 1}", index, position) }
    Circuits::RebuildStandings.call(@circuit)
  end

  test "the panel lists the player's events with their points and marks the best three as counting" do
    get player_circuit_path(@circuit, player_id: @player.id), headers: FRAME

    assert_response :success
    assert_select "turbo-frame#circuit_player [data-circuit-player]" do
      assert_select "[data-player-name]", text: @player.name
      assert_select "[data-player-points]", text: "1100"
      assert_select "[data-player-place]", text: "#2"
      assert_select "[data-player-event]", 4
      assert_select "[data-player-event][data-counts=true]", 3
      assert_select "[data-player-event][data-counts=false]", 1, "the fourth result is left out"
      # A green tick or a red cross instead of the words (owner, 2026-12-08); the word stays for screen readers.
      assert_select "[data-player-event][data-counts=true] .cp-in[data-counts-mark][title=Counts] svg", 3
      assert_select "[data-player-event][data-counts=false] .cp-out[data-counts-mark] .sr-only", text: "Not counted"
      assert_select "[data-player-event]:first-child", text: /Stage 1.*Bronze.*1000/m
      assert_select "[data-player-event]:first-child [data-player-tier][data-tone=bronze]", text: "Bronze"
      # Each row carries its tier's colour as a bar on the left (owner, 2026-12-07).
      assert_select "[data-player-event][data-tone=bronze]", 4
      assert_select "[data-player-event] [data-player-event-banner]", 0, "no event banners behind the rows"
      assert_select "a[data-player-profile][data-turbo-frame=_top][href=?]", profile_path("player-one")
    end
  end

  test "a private profile gets no profile link, and a player outside the standings is not found" do
    users(:player_one).update!(visibility: "private")
    get player_circuit_path(@circuit, player_id: @player.id), headers: FRAME
    assert_select "[data-circuit-player]"
    assert_select "a[data-player-profile]", 0

    get player_circuit_path(@circuit, player_id: players(:player_three).id), headers: FRAME
    assert_response :not_found
  end

  test "the standings name opens the panel, and the address alone goes to the circuit page" do
    get circuit_path(@circuit)
    assert_select "turbo-frame#circuit_player"
    assert_select "[data-circuit-standings] a[data-turbo-frame=circuit_player][href=?]",
                  player_circuit_path(@circuit, player_id: @player.id), text: @player.name

    get player_circuit_path(@circuit, player_id: @player.id)
    assert_redirected_to circuit_path(@circuit)
  end

  private

  def finished(name, weeks, position)
    event = Tournament.create!(name: name, event_organizer: event_organizers(:standard_organizer), circuit: @circuit,
                               state: :finished, start_time: (10 - weeks).weeks.ago, end_time: (10 - weeks).weeks.ago)
    places = { @player => position, players(:player_two) => position == 1 ? 2 : 1 }
    places.each do |player, place|
      entry = event.event_participants.create!(player: player, accepted_terms: true)
      entry.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
