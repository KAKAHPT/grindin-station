# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09: the save button at the right of an event ticket's lower part; saving stays on the page.
class SaveEventTest < ApplicationSystemTestCase
  test "saving from a ticket presses the button in place" do
    event = events(:medium_tournament)
    sign_in_as users(:player_one)
    visit events_path(view: "grid")
    button = ".lp-evr-stub [data-save-event='#{event.id}'] button"
    find(button, match: :first).click
    assert_selector "#{button}[aria-pressed=true]", minimum: 1
    assert_current_path events_path(view: "grid")
    assert SavedEvent.exists?(user: users(:player_one), event: event)

    # At the right of the ticket's lower part, on the enrolled count's line, above the buttons (clear of the
    # cover's date and of Register).
    spot = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lp-evr-stub")].map((stub) => {
        const s = stub.getBoundingClientRect(), b = stub.querySelector(".save-btn").getBoundingClientRect();
        const a = stub.querySelector(".lp-evr-act").getBoundingClientRect();
        return Math.round(s.right - b.right) <= 16 && b.bottom <= a.top; })
    JS
    assert(spot.all?, "every ticket: save at the right, above the buttons")
  end
end
