# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09: the save button at the right of an event ticket's lower part; saving stays on the page. Since
# the C1 ticket (2026-12-13) it ends the foot's one line.
class SaveEventTest < ApplicationSystemTestCase
  test "saving from a ticket presses the button in place" do
    event = events(:medium_tournament)
    sign_in_as users(:player_one)
    visit events_path(view: "grid")
    button = "[data-ticket-foot] [data-save-event='#{event.id}'] button"
    find(button, match: :first).click
    assert_selector "#{button}[aria-pressed=true]", minimum: 1
    assert_current_path events_path(view: "grid")
    assert SavedEvent.exists?(user: users(:player_one), event: event)

    # At the right end of the ticket's foot.
    spot = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-ticket-foot]")].map((foot) => {
        const s = foot.getBoundingClientRect(), b = foot.querySelector(".save-btn").getBoundingClientRect();
        return Math.round(s.right - b.right) <= 16; })
    JS
    assert(spot.all?, "every ticket: save at the right end of the foot")
  end
end
