# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: the player panel on a circuit must come and go smoothly. It slides in, slides out again when
# closed (it used to vanish at once), does not slide in a second time when another player is picked while it is open,
# and scrolling inside it never scrolls the page behind.
class CircuitPlayerPanelTest < ApplicationSystemTestCase
  setup do
    @circuit = circuits(:standard_circuit)
    [1, 2].each_with_index do |position, index|
      event = Tournament.create!(name: "Stage #{index + 1}", event_organizer: event_organizers(:standard_organizer),
                                 circuit: @circuit, state: :finished, start_time: (10 - index).weeks.ago,
                                 end_time: (10 - index).weeks.ago)
      { players(:player_one) => position, players(:player_two) => 3 - position }.each do |player, place|
        entry = event.event_participants.create!(player: player, accepted_terms: true)
        entry.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
      end
    end
    Circuits::RebuildStandings.call(@circuit)
  end

  test "the panel slides out when closed and keeps still when another player is picked" do
    visit circuit_path(@circuit)
    first("[data-circuit-standings] a[data-turbo-frame=circuit_player]").click
    assert_selector "[data-circuit-player]"
    overscroll = page.evaluate_script("getComputedStyle(document.querySelector('.cp-list')).overscrollBehaviorY")
    assert_equal "contain", overscroll

    all("[data-circuit-standings] a[data-turbo-frame=circuit_player]", minimum: 2)[1]
      .execute_script("this.click()")
    assert_selector ".cp-panel.cp-swap[data-circuit-player]"
    assert_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.cp-panel')).animationName")

    find(".cp-x").click
    assert_selector "turbo-frame#circuit_player.cp-leaving [data-circuit-player]"
    assert_no_selector "[data-circuit-player]"
  end
end
