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

  # Owner, 2026-12-09, in Chrome: the card a darker grey that sits back, "100 cards" white, the buttons white with
  # black text, and the link box the events' search field (short, raised grey), not a full-width box.
  test "the card sits back, its count and buttons are clear, the link box is the events' field" do
    previous = ENV.fetch("MOXFIELD_USER_AGENT", nil)
    ENV["MOXFIELD_USER_AGENT"] = "MoxKey; test"
    sign_in_as users(:player_one)
    visit decks_path
    css =
      lambda { |selector, prop|
        page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{prop}")
      }
    assert_equal "rgb(57, 62, 69)", css.call("[data-deck=ready]", "backgroundColor")
    assert_equal "rgb(255, 255, 255)", css.call("[data-deck=ready] [data-deck-count]", "color")
    %w[button.btn-secondary a.btn-secondary button.btn-danger].each do |button|
      assert_equal "rgb(240, 242, 245)", css.call("[data-deck=ready] .deck-acts #{button}", "backgroundColor"), button
      assert_equal "rgb(17, 19, 22)", css.call("[data-deck=ready] .deck-acts #{button}", "color"), button
    end
    tops = page.evaluate_script("[...document.querySelectorAll('[data-deck=ready] .deck-acts .btn')]" \
                                ".map((b) => Math.round(b.getBoundingClientRect().top))")
    assert_equal 3, tops.size
    assert_equal 1, tops.uniq.size, "Refresh, Open on Moxfield and Remove share one row"
    assert_equal "rgb(63, 69, 77)", css.call("[data-deck-add] label", "backgroundColor")
    assert_operator page.evaluate_script("document.querySelector('[data-deck-add] label').offsetWidth"), :<=, 440
    assert_equal "rgb(240, 242, 245)", css.call("[data-deck-add] [type=submit]", "backgroundColor")
  ensure
    ENV["MOXFIELD_USER_AGENT"] = previous
  end
end
