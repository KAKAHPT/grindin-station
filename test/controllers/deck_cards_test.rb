# frozen_string_literal: true

require "test_helper"

# My decks' card views (2026-12-09): View cards opens the stored cards in a frame under the deck cards, never Moxfield.
class DeckCardsTest < ActionDispatch::IntegrationTest
  ORACLE = "726e8b29-13e9-4138-b6a9-d2a0d8188d1c"

  def sign_in(user = users(:player_one))
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end

  def with_card_data(deck)
    oracle = { "name" => "Thassa's Oracle", "quantity" => 1, "group" => "Creature", "scryfall_id" => ORACLE,
               "cmc" => 2, "mana_cost" => "{U}{U}" }
    sea = { "name" => "Underground Sea", "quantity" => 1, "group" => "Land",
            "scryfall_id" => "9a0bf1b3-12f2-4c9b-8b5b-8bc4b2c1f0e0", "cmc" => 0, "mana_cost" => "" }
    deck.update!(data: deck.data.merge("cards" => [oracle, sea]))
    deck
  end

  # Owner, 2026-12-09: under the large preview, the pictures of the deck's two commanders.
  test "the commanders' pictures sit under the large preview" do
    sign_in
    deck = with_card_data(decks(:four_c_p))
    get cards_deck_path(deck), headers: { "Turbo-Frame" => "deck_cards" }
    assert_select ".dk-preview [data-deck-preview-image] ~ [data-deck-commanders] img[data-deck-card]", count: 2
    assert_select "[data-deck-commanders] img[src*='20e13fc2-c4dd-4875-be32-e04d954e658d'][alt=?]",
                  "Kraum, Ludevic's Opus"
    assert_select "[data-deck-commanders] img[src*='cec4983f-c2ec-4bf5-9f14-e75f0a2788a6'][alt=?]", "Tymna the Weaver"
  end

  test "My decks gives each ready deck a View cards button beside Refresh, Open on Moxfield under them" do
    sign_in
    get decks_path
    assert_select "#deck_#{decks(:four_c_p).id} .deck-acts" do
      assert_select ".deck-acts-row:first-child a[data-deck-cards-open]", text: /View cards/
      assert_select ".deck-acts-row:first-child form", text: /Refresh/
      assert_select ".deck-acts-row:last-child a", text: "Open on Moxfield"
    end
    assert_select "turbo-frame#deck_cards"
  end

  test "the cards open in the frame with the four views, pictures, costs and the preview" do
    deck = with_card_data(decks(:four_c_p))
    sign_in
    stub = stub_request(:any, /moxfield/)
    get cards_deck_path(deck), headers: { "Turbo-Frame" => "deck_cards" }
    assert_response :success
    assert_select "turbo-frame#deck_cards [data-deck-cards='#{deck.id}']" do
      assert_select "[data-deck-view-button]", 4
      assert_select "[data-deck-view=stacks] img[src*='#{ORACLE}']"
      assert_select "[data-deck-view=list] [data-deck-row] img[alt='{U}']", 2
      assert_select "[data-deck-view=mana] [data-mana-column]", 8
      assert_select "[data-deck-preview-image]"
      assert_select "[data-deck-refresh-note]", 0
    end
    assert_not_requested stub
  end

  test "an older deck without pictures says a Refresh brings them" do
    sign_in
    get cards_deck_path(decks(:four_c_p)), headers: { "Turbo-Frame" => "deck_cards" }
    assert_select "[data-deck-refresh-note]"
  end

  test "another player's deck is not found and a plain visit goes back to My decks" do
    sign_in(users(:player_two))
    get cards_deck_path(decks(:four_c_p)), headers: { "Turbo-Frame" => "deck_cards" }
    assert_response :not_found
    sign_in
    get cards_deck_path(decks(:four_c_p))
    assert_redirected_to decks_path
  end
end
