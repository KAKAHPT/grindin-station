# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-08, on an iPhone: in the event's Registration box the Commander field turned dark grey while typing,
# with the dark letters almost unreadable, while the other fields stay light. On a phone the Registration and You
# boxes' fields stay white with black text while typing and when a pick from the commander list fills them.
class PhoneFieldFocusTest < ApplicationSystemTestCase
  LIGHT = "rgb(255, 255, 255)"
  DARK_TEXT = "rgb(17, 19, 21)"
  # The phone rule's box-shadow for a field filled from the list, as the browser reads it.
  AUTOFILL_SHADOW_JS = <<~JS
    (() => {
      for (const sheet of document.styleSheets) {
        let rules; try { rules = sheet.cssRules; } catch { continue; } // the fonts' sheet is another site's
        for (const media of rules) {
          if (!media.media || !media.conditionText.includes("639.98px")) continue;
          for (const rule of media.cssRules) {
            if (rule.selectorText?.includes("[data-registration]") && rule.selectorText.includes("autofill")) {
              const box = document.createElement("i"); box.style.boxShadow = rule.style.boxShadow;
              document.body.append(box); const seen = getComputedStyle(box).boxShadow; box.remove(); return seen;
            }
          }
        }
      }
      return null;
    })()
  JS

  test "on a phone the commander field stays light with dark text while typing" do
    event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    user = users(:player_one)
    user.update!(password: "password123")
    Registrations::Enroll.call(event: event, player: user.player)
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_event_path(event.slug)

    # The commander field is on the You card, once registered (owner, 2026-12-10).
    field = "[data-you] [data-commander-field='0']"
    find(field).click
    find(field).send_keys("Tym")
    look = page.evaluate_script(<<~JS)
      (() => { const f = document.querySelector("#{field}"); const s = getComputedStyle(f);
               return { focused: document.activeElement === f, bg: s.backgroundColor, color: s.color } })()
    JS
    assert look["focused"]
    assert_equal LIGHT, look["bg"]
    assert_equal DARK_TEXT, look["color"]
    assert_equal "rgb(255, 255, 255) 0px 0px 0px 1000px inset", autofill_shadow
  end

  private

  # The light look a field keeps when a pick from the list fills it (the browser's autofill state cannot be set from
  # a test, so the phone rule is read from the stylesheet).
  def autofill_shadow
    page.evaluate_script(AUTOFILL_SHADOW_JS)
  end
end
