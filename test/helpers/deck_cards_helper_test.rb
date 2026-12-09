# frozen_string_literal: true

require "test_helper"

# My decks' card views (2026-12-09): pictures and mana symbols from Scryfall, columns by mana value.
class DeckCardsHelperTest < ActionView::TestCase
  include DecksHelper

  ORACLE = "726e8b29-13e9-4138-b6a9-d2a0d8188d1c"

  test "a card's picture comes from its scryfall id, none without one" do
    assert_equal "https://cards.scryfall.io/normal/front/7/2/#{ORACLE}.jpg",
                 deck_card_image_url({ "scryfall_id" => ORACLE })
    assert_nil deck_card_image_url({ "name" => "Old deck card" })
    assert_nil deck_card_image_url({ "scryfall_id" => "x);url(//evil.test" })
  end

  test "a mana cost is drawn as Scryfall's symbols, slashes left out of the file name" do
    html = deck_mana_cost("{2}{U/P}{W}")
    assert_equal 3, html.scan("<img").size
    assert_includes html, "https://svgs.scryfall.io/card-symbols/2.svg"
    assert_includes html, "https://svgs.scryfall.io/card-symbols/UP.svg"
    assert_includes html, 'alt="{U/P}"'
    assert_equal "", deck_mana_cost("")
    assert_not_includes deck_mana_cost("{U}<script>"), "script"
  end

  test "mana value columns run 0 to 7 and up, lands and unknown values left out" do
    cards = [card("Creature", 2), card("Instant", 9), card("Land", 0), card("Artifact", nil), card("Artifact", 0)]
    columns = deck_mana_value_columns(cards)
    assert_equal 8, columns.size
    assert_equal [1, 0, 1, 0, 0, 0, 0, 1], columns.map(&:size)
  end

  test "the average mana value counts every copy of the cards that are not lands" do
    cards = [card("Creature", 2), card("Instant", 1, 2), card("Land", 0, 30)]
    assert_equal "1.33", deck_average_mana_value(cards)
    assert_nil deck_average_mana_value([{ "group" => "Land", "cmc" => 0, "quantity" => 1 }])
  end

  test "an older deck without pictures asks for a Refresh" do
    assert deck_cards_need_refresh?([{ "name" => "A" }])
    assert_not deck_cards_need_refresh?([{ "name" => "A", "scryfall_id" => ORACLE, "cmc" => 2 }])
  end

  private

  def card(group, cmc, quantity = 1) = { "group" => group, "cmc" => cmc, "quantity" => quantity }
end
