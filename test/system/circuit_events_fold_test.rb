# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-07: the circuit page's events hide behind See all events on phones and computers; the top bar's
# Sign in is white with black text on a phone; the tier cards' deck holds the taller option B card on a phone.
class CircuitEventsFoldTest < ApplicationSystemTestCase
  setup do
    @circuit = Circuit.create!(name: "Liga Teste 2026", event_organizer: event_organizers(:standard_organizer))
    event = TournamentBuilder.build(players: 2, organizer: @circuit.event_organizer, state: :registration_open)
    event.update!(circuit: @circuit)
  end

  test "See all events opens the circuit's events" do
    visit circuit_path(@circuit)

    assert_no_selector "[data-circuit-all-events] [data-ticket-grid]"
    find("[data-circuit-next-events] [data-circuit-see-all]").click
    assert_selector "[data-circuit-all-events] [data-ticket-grid]"
  end

  test "on a phone the deck's cards stay under How points are given and Sign in is white" do
    use_phone_viewport
    visit_as_returning circuit_path(@circuit)

    seen = page.evaluate_script(<<~JS)
      (() => {
        const cap = document.querySelector(".cx-cap").getBoundingClientRect();
        const top = Math.min(...[...document.querySelectorAll(".cx-zone .tier-card")].map((c) => c.getBoundingClientRect().top));
        const sign = getComputedStyle(document.querySelector("a[data-topbar-sign-in]"));
        return { capBottom: cap.bottom, cardsTop: top, signBg: sign.backgroundColor, signText: sign.color };
      })()
    JS
    assert_operator seen["cardsTop"], :>=, seen["capBottom"], "the cards climb over How points are given"
    assert_equal "rgb(255, 255, 255)", seen["signBg"]
    assert_equal "rgb(17, 19, 22)", seen["signText"]
  end
end
