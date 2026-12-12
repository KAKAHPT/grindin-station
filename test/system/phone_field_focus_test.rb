# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-08, on an iPhone: in the event's Registration box the Commander field turned dark grey while typing,
# with the dark letters almost unreadable, while the other fields stay light. On a phone the Registration and You
# boxes' fields stay white with black text while typing and when a pick from the commander list fills them.
# New look (owner's pick C for decklists, 2026-12-12): the You box's fields are dark with white letters and keep that
# look while typing and when a pick from the list fills them.
class PhoneFieldFocusTest < ApplicationSystemTestCase
  DARK_FIELD = "rgba(255, 255, 255, 0.06)"
  WHITE = "rgb(255, 255, 255)"
  # The You box's rule for a field filled from the list (autofill), as the browser reads its box-shadow.
  AUTOFILL_SHADOW_JS = <<~'JS'
    (() => {
      const walk = (rules) => {
        for (const rule of rules) {
          if (/\[data-you\] \.field-input:(-webkit-)?autofill/.test(rule.selectorText || "") && !rule.selectorText.includes("card-soft")) {
            const box = document.createElement("i"); box.style.boxShadow = rule.style.boxShadow;
            document.body.append(box); const seen = getComputedStyle(box).boxShadow; box.remove(); return seen;
          }
          if (rule.cssRules) { const found = walk(rule.cssRules); if (found) return found; }
        }
        return null;
      };
      for (const sheet of document.styleSheets) {
        let rules; try { rules = sheet.cssRules; } catch { continue; } // the fonts' sheet is another site's
        const found = walk(rules); if (found) return found;
      }
      return null;
    })()
  JS

  test "on a phone the commander field keeps its dark look with white text while typing" do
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
    assert_equal DARK_FIELD, look["bg"]
    assert_equal WHITE, look["color"]
    assert_equal "rgb(42, 46, 52) 0px 0px 0px 1000px inset", autofill_shadow
  end

  private

  # The dark look a field keeps when a pick from the list fills it (the browser's autofill state cannot be set from
  # a test, so the rule is read from the stylesheet).
  def autofill_shadow
    page.evaluate_script(AUTOFILL_SHADOW_JS)
  end
end
