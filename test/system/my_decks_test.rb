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

  # Owner, 2026-12-09, in Chrome: the card a darker grey that sits back, "100 cards" white, Refresh white with black
  # text, Open on Moxfield black with white text, Remove a soft red. Later that day (card views): View cards (white)
  # beside Refresh, Open on Moxfield and Remove on the row under them.
  test "the card sits back, its count is white, View cards beside Refresh and Open on Moxfield under them" do
    sign_in_as users(:player_one)
    visit decks_path
    card = "[data-deck=ready]"
    assert_equal "rgb(57, 62, 69)", style_of(card, "backgroundColor")
    assert_equal "rgb(255, 255, 255)", style_of("#{card} [data-deck-count]", "color")
    { "a.deck-view-btn" => ["rgb(255, 255, 255)", "rgb(17, 19, 22)"],
      "button.btn-secondary" => ["rgb(240, 242, 245)", "rgb(17, 19, 22)"],
      "a[target=_blank]" => ["rgb(17, 19, 22)", "rgb(255, 255, 255)"],
      ".btn-danger" => ["rgb(244, 207, 207)", "rgb(122, 22, 32)"] }.each do |button, (background, text)|
      assert_equal background, style_of("#{card} .deck-acts #{button}", "backgroundColor"), button
      assert_equal text, style_of("#{card} .deck-acts #{button}", "color"), button
    end
    rows = page.evaluate_script("[...document.querySelectorAll('#{card} .deck-acts-row')]" \
                                ".map((row) => [...row.querySelectorAll('.btn')].map((b) => b.textContent.trim()))")
    expected = [[I18n.t("decks.cards_view.view"), I18n.t("decks.refresh")],
                [I18n.t("decks.open"), I18n.t("decks.remove")]]
    assert_equal expected, rows
  end

  # Owner, 2026-12-09: the link box is the events' search field (short, raised grey), not a full-width box.
  test "the link box is the events' search field with a white Add deck" do
    previous = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    sign_in_as users(:player_one)
    visit decks_path
    assert_equal "rgb(63, 69, 77)", style_of("[data-deck-add] label", "backgroundColor")
    assert_operator page.evaluate_script("document.querySelector('[data-deck-add] label').offsetWidth"), :<=, 440
    assert_equal "rgb(240, 242, 245)", style_of("[data-deck-add] [type=submit]", "backgroundColor")
  ensure
    ENV["MOXFIELD_USER_AGENT"] = previous
  end

  private

  def style_of(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
