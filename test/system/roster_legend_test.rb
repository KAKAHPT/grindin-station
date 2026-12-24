# frozen_string_literal: true

require "application_system_test_case"

# The names of the roster's symbols under the table (owner, 2026-12-24): only on a touch screen; with a mouse each
# button says its own name.
class RosterLegendTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false) }

  test "a computer has no legend, a phone has it" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    assert_selector "[data-roster-rows] [data-tip]", minimum: 4
    # CI's headless Chrome on Linux has no mouse: nothing hovers there, so the names show.
    assert_selector "[data-roster-legend]", count: page.evaluate_script("matchMedia('(hover: hover)').matches") ? 0 : 1

    use_phone_viewport(width: 390, height: 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    assert_selector "[data-roster-legend]"
    assert_no_selector "[data-roster-legend]", text: I18n.t("organizer.roster.promote")
  end
end
