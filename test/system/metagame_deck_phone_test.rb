# frozen_string_literal: true

require "application_system_test_case"

# A decklist opened from a finished tournament's Metagame on a phone: one view, the list, as wide as the page, with its
# name clear of the bars held at the top; closed, the page is back at the player it was opened from.
class MetagameDeckPhoneTest < ApplicationSystemTestCase
  include MetagameWorld

  LONG = "Bruvac the Grandiloquent, Keeper of Many Words // The Hourglass of Every Morning"
  CARDS =
    [[LONG, "Creature"], ["Thassa's Oracle", "Creature"], ["Underground Sea", "Land"]].map do |name, group|
      { name: name, quantity: 1, group: group, cmc: 5, mana_cost: "{X}{2}{U}{U}{B/P}" }
    end
  LOCALES = %w[en pt es].freeze
  # Anything past the page's own margins, and any text wider than its place.
  OUTSIDE = <<~JS
    [...document.querySelectorAll("#deck_cards *")].filter((part) => {
      const box = part.getBoundingClientRect();
      return part.checkVisibility() && (box.right > innerWidth - 8 || box.left < 15 ||
        (!part.children.length && part.clientWidth && part.scrollWidth > part.clientWidth + 1));
    }).map((part) => part.outerHTML.slice(0, 90))
  JS
  PLACES = <<~JS
    Object.fromEntries([["name", "#deck_cards h2"], ["close", "#deck_cards .dk-close"], ["bar", ".event-bar"]]
      .map(([key, part]) => [key, document.querySelector(part).getBoundingClientRect().toJSON()]))
  JS

  setup do
    @event = finished_tournament(at: 1.week.ago, country: "PT", name: "Lisbon Cup",
                                 commanders: ["Kraum, Ludevic's Opus / Tymna the Weaver"] + ([nil] * 7))
    @event.event_participants.find_by!(final_position: 1)
      .update_columns(deck_snapshot: decks(:four_c_p).data.merge("cards" => CARDS), # rubocop:disable Rails/SkipsModelValidations
                      decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
  end

  teardown { touch(false) }

  [[320, 640], [390, 844], [844, 390]].each do |width, height|
    test "at #{width} px the decklist is the list alone, whatever view was seen last, inside the page" do
      use_phone_viewport(width: width, height: height)
      touch(true)
      LOCALES.each do |locale|
        visit play_metagame_path(@event.slug, tab: "top", locale: locale)
        page.execute_script("localStorage.setItem('deck_cards_view', 'mana')")
        find("a.mm-deck").click
        assert_selector "#deck_cards [data-deck-view=list]"
        assert_no_selector "#deck_cards [data-deck-view=mana], #deck_cards .dk-seg, #deck_cards .dk-preview"
        outside = page.evaluate_script(OUTSIDE)
        assert_empty outside, "#{locale}: #{outside.inspect}"
        places = page.evaluate_script(PLACES)
        assert_operator places["close"]["left"], :>=, places["name"]["right"], "the × stands beside the name"
        assert_operator places["close"]["top"], :<, places["name"]["bottom"]
      end
    end
  end

  test "the Menu bar does not cover the deck's name, and closing leads back to the player" do
    use_phone_viewport(height: 560)
    visit play_metagame_path(@event.slug, tab: "top")
    find("a.mm-deck").click
    assert_selector "[data-deck-cards]"
    sleep 0.8
    places = page.evaluate_script(PLACES)
    assert_operator places["name"]["top"], :>=, places["bar"]["bottom"]

    find("#deck_cards .dk-close").click
    assert_no_selector "[data-deck-cards]"
    sleep 0.8
    place = find("a.mm-deck").evaluate_script("this.getBoundingClientRect().top")
    assert_includes 100..520, place, "the player it was opened from is in sight"
  end

  private

  def touch(on)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: on, maxTouchPoints: 5)
  end
end
