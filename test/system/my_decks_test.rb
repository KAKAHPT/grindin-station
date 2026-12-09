# frozen_string_literal: true

require "application_system_test_case"

class MyDecksTest < ApplicationSystemTestCase
  test "the card shows commanders, four mana symbols and the update date in plain green" do
    sign_in_as users(:player_one)
    visit decks_path
    within "[data-deck=ready]" do
      assert_text "4CP"
      assert_text "Tymna the Weaver"
      assert_selector "img.deck-pip", count: 4
      assert_selector "[data-deck-updated=fresh]"
      assert_button I18n.t("decks.refresh")
      assert_link I18n.t("decks.open")
      assert_button I18n.t("decks.remove")
    end
    style = page.evaluate_script(<<~JS)
      (() => { const s = getComputedStyle(document.querySelector("[data-deck-updated]"));
               return [s.color, s.fontWeight, s.backgroundColor]; })()
    JS
    assert_equal ["rgb(134, 232, 168)", "500", "rgba(0, 0, 0, 0)"], style
  end
end
