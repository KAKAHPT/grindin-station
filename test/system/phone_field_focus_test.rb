# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-08, on an iPhone: in the event's Registration box the Commander field turned dark grey while typing,
# with the dark letters almost unreadable, while the other fields stay light. On a phone the Registration and You
# boxes' fields stay light with dark text while typing too.
class PhoneFieldFocusTest < ApplicationSystemTestCase
  LIGHT = "rgb(238, 240, 242)"
  DARK_TEXT = "rgb(43, 48, 54)"

  test "on a phone the commander field stays light with dark text while typing" do
    event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    user = users(:player_one)
    user.update!(password: "password123")
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_event_path(event.slug)

    field = "[data-registration] [data-commander-field='0']"
    find(field).click
    find(field).send_keys("Tym")
    look = page.evaluate_script(<<~JS)
      (() => { const f = document.querySelector("#{field}"); const s = getComputedStyle(f);
               return { focused: document.activeElement === f, bg: s.backgroundColor, color: s.color } })()
    JS
    assert look["focused"]
    assert_equal LIGHT, look["bg"]
    assert_equal DARK_TEXT, look["color"]
  end
end
