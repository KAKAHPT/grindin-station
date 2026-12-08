# frozen_string_literal: true

require "application_system_test_case"

# The landing on a phone (390 px).
class LandingPhoneTest < ApplicationSystemTestCase
  test "on a phone the landing never scrolls sideways" do
    use_phone_viewport
    visit root_path

    assert_selector "h1", text: "No one sits"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    # Find an event and See the numbers fill their row, so it sits centred (owner, 2026-12-08).
    gaps = page.evaluate_script(<<~JS)
      (() => {
        const row = document.querySelector(".hc-cta").getBoundingClientRect()
        const buttons = [...document.querySelectorAll(".hc-cta .hc-btn")].map((b) => b.getBoundingClientRect())
        return [buttons[0].left - row.left, row.right - buttons[buttons.length - 1].right]
      })()
    JS
    assert_in_delta 0, gaps.first, 1
    assert_in_delta 0, gaps.last, 1
  end

  test "on a phone every how-it-works step reads from the left" do
    use_phone_viewport
    visit root_path

    aligns = page.evaluate_script(
      "[...document.querySelectorAll('.hc-ti-txt')].map((text) => getComputedStyle(text).textAlign)"
    )
    assert_equal ["left"] * 4, aligns
  end
end
