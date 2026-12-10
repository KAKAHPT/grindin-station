# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-10: on My decks a ready deck's buttons (View cards, Refresh, Open on Moxfield, Remove) fold behind a
# + beside its name, as the + elsewhere; the + turns into a - while they show. A deck that failed keeps its
# buttons in sight: it needs one.
class MyDecksFoldTest < ApplicationSystemTestCase
  setup do
    users(:player_one).decks.create!(moxfield_id: "BrokenDeck1", name: "Broken", state: "failed",
                                     failure: "unavailable")
    sign_in_as users(:player_one)
  end

  test "a ready deck's buttons open and close with the +" do
    visit decks_path
    card = "#deck_#{decks(:four_c_p).id}"

    assert_no_button I18n.t("decks.refresh")
    assert_no_link I18n.t("decks.open")
    find("#{card} [data-deck-fold]").click
    within(card) do
      assert_link I18n.t("decks.cards_view.view")
      assert_button I18n.t("decks.refresh")
      assert_link I18n.t("decks.open")
      assert_button I18n.t("decks.remove")
    end
    find("#{card} [data-deck-fold]").click
    within(card) { assert_no_link I18n.t("decks.open") }
  end

  test "a deck that failed shows Try again and Remove without a +" do
    visit decks_path
    within("[data-deck=failed]") do
      assert_no_selector "[data-deck-fold]"
      assert_button I18n.t("decks.try_again")
      assert_button I18n.t("decks.remove")
    end
  end

  test "on a phone the + opens the buttons too, on one row inside the card" do
    use_phone_viewport
    visit decks_path
    card = "#deck_#{decks(:four_c_p).id}"
    within(card) { assert_no_button I18n.t("decks.refresh") }
    find("#{card} [data-deck-fold]").click
    within(card) do
      assert_button I18n.t("decks.refresh")
      assert_link I18n.t("decks.open")
    end
  end
end
