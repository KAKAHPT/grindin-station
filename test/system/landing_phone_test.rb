# frozen_string_literal: true

require "application_system_test_case"

# The landing on a phone (390 px).
class LandingPhoneTest < ApplicationSystemTestCase
  test "on a phone the landing never scrolls sideways and the films fit the screen" do
    use_phone_viewport
    visit root_path

    assert_selector "h1", text: "No one sits"
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")

    edges = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("video[data-home-film], a[data-see-all-events]")].map((node) => {
        const box = node.getBoundingClientRect()
        return box.left >= 0 && box.right <= window.innerWidth && box.width > 300
      })
    JS
    assert_equal [true] * 3, edges
  end

  test "on a phone the tour film comes before its chapters" do
    use_phone_viewport
    visit root_path

    above = page.evaluate_script(<<~JS)
      document.querySelector("video[data-home-film=tour]").getBoundingClientRect().bottom <=
        document.querySelector("[data-chapter]").getBoundingClientRect().top
    JS
    assert above
  end
end
