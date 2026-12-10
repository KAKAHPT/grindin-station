# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-09 (mock-up approved): on a computer View cards opens the deck's cards under the deck cards, which keep
# their size and look (only a white ring on the open one); four views, a large preview, Hide cards / ✕ / Escape close.
# Phones keep My decks as it was.
class MyDecksCardsTest < ApplicationSystemTestCase
  ORACLE = "726e8b29-13e9-4138-b6a9-d2a0d8188d1c"
  SEA = "9a0bf1b3-12f2-4c9b-8b5b-8bc4b2c1f0e0"

  setup do
    deck = decks(:four_c_p)
    oracle = { "name" => "Thassa's Oracle", "quantity" => 1, "group" => "Creature", "scryfall_id" => ORACLE, "cmc" => 2,
               "mana_cost" => "{U}{U}" }
    sea = { "name" => "Underground Sea", "quantity" => 1, "group" => "Land", "scryfall_id" => SEA, "cmc" => 0,
            "mana_cost" => "" }
    deck.update!(data: deck.data.merge("cards" => [oracle, sea]))
    second = deck.data.merge("name" => "Kinnan", "commanders" => ["Kinnan, Bonder Prodigy"])
    users(:player_one).decks.create!(moxfield_id: "SecondDeck1", name: "Kinnan", state: "ready", imported_at: 1.day.ago,
                                     data: second)
  end

  test "View cards opens the cards under the decks, which keep their size; Hide cards closes them" do
    sign_in_as users(:player_one)
    visit decks_path
    open_deck_buttons("#deck_#{decks(:four_c_p).id}")
    heights = card_heights
    within("#deck_#{decks(:four_c_p).id}") { click_link I18n.t("decks.cards_view.view") }
    assert_selector "#deck_cards [data-deck-cards='#{decks(:four_c_p).id}']"
    assert_equal heights, card_heights
    assert_selector "#deck_#{decks(:four_c_p).id}.dk-on"
    within("#deck_#{decks(:four_c_p).id}") { assert_link I18n.t("decks.cards_view.hide") }
    assert_operator page.evaluate_script("document.querySelector('#deck_cards').getBoundingClientRect().top"), :>,
                    page.evaluate_script("document.querySelector('[data-deck-grid]').getBoundingClientRect().top")

    wait_for_scroll_to_stop # opening the cards scrolls smoothly to them; a click during the scroll misses the button
    click_button I18n.t("decks.cards_view.list")
    assert_selector "[data-deck-view=list].on [data-deck-row]", count: 2
    find("[data-deck-row][data-name='Underground Sea']").hover
    assert_includes find("[data-deck-preview-image]", visible: :all)[:src], SEA

    within("#deck_#{decks(:four_c_p).id}") { click_link I18n.t("decks.cards_view.hide") }
    assert_no_selector "[data-deck-cards]"
    assert_no_selector ".deck-card.dk-on"
    within("#deck_#{decks(:four_c_p).id}") { assert_link I18n.t("decks.cards_view.view") }
  end

  test "another deck switches the panel and keeps the view; Escape closes" do
    sign_in_as users(:player_one)
    visit decks_path
    other = users(:player_one).decks.find_by!(moxfield_id: "SecondDeck1")
    open_deck_buttons("#deck_#{decks(:four_c_p).id}")
    open_deck_buttons("#deck_#{other.id}")
    within("#deck_#{decks(:four_c_p).id}") { click_link I18n.t("decks.cards_view.view") }
    click_button I18n.t("decks.cards_view.grid")
    within("#deck_#{other.id}") { click_link I18n.t("decks.cards_view.view") }
    assert_selector "[data-deck-cards='#{other.id}'] [data-deck-view=grid].on"
    assert_selector ".deck-card.dk-on", count: 1
    find("body").send_keys(:escape)
    assert_no_selector "[data-deck-cards]"
  end

  test "phones keep My decks as it was: no View cards" do
    use_phone_viewport
    sign_in_as users(:player_one)
    visit decks_path
    assert_selector "[data-deck=ready]"
    assert_no_selector "[data-deck-cards-open]"
    open_deck_buttons
    tops = page.evaluate_script("[...document.querySelector('[data-deck=ready]').querySelectorAll('.deck-acts .btn')]" \
                                ".filter((b) => b.offsetParent).map((b) => Math.round(b.getBoundingClientRect().top))")
    assert_equal 3, tops.size
    assert_equal 1, tops.uniq.size, "Refresh, Open on Moxfield and Remove share one row on a phone, as before"
  end

  private

  # The deck's buttons fold behind the + on its date line (owner, 2026-12-10).
  def open_deck_buttons(card = "[data-deck=ready]")
    first("#{card} [data-deck-fold]").click
  end

  def card_heights
    page.evaluate_script("[...document.querySelectorAll('.deck-card')]" \
                         ".map((c) => Math.round(c.getBoundingClientRect().height))")
  end

  def wait_for_scroll_to_stop
    previous = nil
    20.times do
      now = page.evaluate_script("window.scrollY")
      break if now == previous

      previous = now
      sleep 0.15
    end
  end
end
