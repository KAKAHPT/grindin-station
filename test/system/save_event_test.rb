# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09: saving from an event ticket stays on the page. The button is on the cover, left of share
# (2026-12-23; it ended the foot's last line before).
class SaveEventTest < ApplicationSystemTestCase
  test "saving from a ticket presses the button in place" do
    event = events(:medium_tournament)
    sign_in_as users(:player_one)
    visit events_path(view: "grid")
    button = ".lp-evr-cov [data-save-event='#{event.id}'] button"
    find(button, match: :first).click
    assert_selector "#{button}[aria-pressed=true]", minimum: 1
    assert_current_path events_path(view: "grid")
    assert SavedEvent.exists?(user: users(:player_one), event: event)
    assert_no_selector "[data-ticket-foot] .save-btn"
  end
end
