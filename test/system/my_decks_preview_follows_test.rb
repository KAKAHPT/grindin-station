# frozen_string_literal: true

require "application_system_test_case"

# In My decks' Grid view the large preview and the commanders stayed at the top of a long deck
# while the page went down. They follow the scroll in every view.
class MyDecksPreviewFollowsTest < ApplicationSystemTestCase
  teardown do # back to what the other tests expect
    page.driver.browser.manage.window.resize_to(1280, 960)
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [])
  end

  ORACLE = "726e8b29-13e9-4138-b6a9-d2a0d8188d1c"

  setup do
    deck = decks(:four_c_p)
    cards =
      Array.new(99) do |i|
        { "name" => "Card #{i}", "quantity" => 1, "group" => "Creature", "scryfall_id" => ORACLE,
          "cmc" => i % 7, "mana_cost" => "{U}" }
      end
    deck.update!(data: deck.data.merge("cards" => cards))
  end

  test "the preview follows the page down a long deck in the Grid view" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    without_card_pictures
    sign_in_as users(:player_one)
    visit decks_path
    first("#deck_#{decks(:four_c_p).id} [data-deck-fold]").click
    within("#deck_#{decks(:four_c_p).id}") { click_link I18n.t("decks.cards_view.view") }
    assert_selector "[data-deck-view=stacks].on"
    sleep 1 # opening the cards scrolls smoothly to them
    click_button I18n.t("decks.cards_view.grid")
    assert_selector "[data-deck-view=grid].on"

    page.execute_script(<<~JS)
      document.querySelectorAll(".dk-grid > img").forEach((card) => { card.style.height = "170px" }); // a card's height
      const panel = document.querySelector("[data-deck-cards]").getBoundingClientRect();
      window.scrollTo({ top: window.scrollY + panel.top + panel.height - window.innerHeight - 40, behavior: "instant" });
    JS
    top = page.evaluate_script("document.querySelector('.dk-preview').getBoundingClientRect().top")
    assert_in_delta 76, top, 2, "the preview sits under the top bar while the page goes down"
  end

  private

  # The pictures come from another site: the test never waits for it.
  def without_card_pictures
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: ["*cards.scryfall.io*"])
  end
end
