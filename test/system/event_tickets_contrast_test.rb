# frozen_string_literal: true

require "application_system_test_case"

# Event tickets stand off the lighter page: each ticket is clearly lighter than the page behind it (owner, 2026-12-05;
# one step lighter again the same evening, option 1 of 3). Since 2026-12-07 the body under the banner is darker on
# purpose; the foot with the buttons keeps the lighter grey that sets the ticket off the page.
class EventTicketsContrastTest < ApplicationSystemTestCase
  test "an event ticket's foot is clearly lighter than the page" do
    visit events_path
    assert_selector ".lp-evr"

    lightness = page.evaluate_script(<<~JS)
      (() => {
        const sum = (el) => getComputedStyle(el).backgroundColor.match(/\\d+/g).slice(0, 3).map(Number).reduce((a, b) => a + b);
        return [sum(document.querySelector(".lp-evr .lp-evr-stub")), sum(document.body)];
      })()
    JS
    ticket, page_background = lightness
    assert_operator ticket - page_background, :>=, 80, "the ticket does not stand off the page"
  end
end
