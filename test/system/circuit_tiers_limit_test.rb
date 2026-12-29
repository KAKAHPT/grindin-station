# frozen_string_literal: true

require "application_system_test_case"

# The circuit's Points card: tiers are added up to five; then "+ Add a tier" goes, and it is back once one is removed.
class CircuitTiersLimitTest < ApplicationSystemTestCase
  test "five tiers at most" do
    organizer = event_organizers(:standard_organizer)
    circuit = Circuit.create!(name: "Tiers", event_organizer: organizer)
    sign_in_as(organizer.user)
    visit organizer_circuit_path(circuit)
    2.times { find(".co-tier-add").click }
    assert_selector "[data-tier-card]", count: 5
    assert_no_selector ".co-tier-add"
    all("[data-tier-card] .co-x").last.click
    assert_selector "[data-tier-card]", count: 4
    assert_selector ".co-tier-add"
  end
end
