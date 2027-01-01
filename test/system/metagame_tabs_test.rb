# frozen_string_literal: true

require "application_system_test_case"

# Commanders · Top cut · Cards on a finished tournament's Metagame: the page stays where it is, and the cards symbol
# opens a public decklist under the cut.
class MetagameTabsTest < ApplicationSystemTestCase
  include MetagameWorld

  PAIR = "Kraum, Ludevic's Opus / Tymna the Weaver"
  PAGES = %w[en pt es].product(%w[commanders top cards]).freeze
  CUT = "[...document.querySelectorAll('[data-meta-tabs] a span')].filter((word) => " \
        "word.scrollWidth > word.clientWidth + 1 && word.clientWidth > 0).map((word) => word.textContent)"
  INSIDE = <<~JS
    [...document.querySelectorAll("[data-metagame] *")].filter((part) => part.checkVisibility() &&
      !part.closest("#deck_cards") && (part.getBoundingClientRect().right > innerWidth + 0.5 ||
      part.getBoundingClientRect().left < 0)).map((part) => part.outerHTML.slice(0, 80))
  JS

  setup do
    @event = finished_tournament(at: 1.week.ago, country: "PT", name: "Lisbon Cup",
                                 commanders: [PAIR, PAIR, "Kinnan, Bonder Prodigy"] + ([nil] * 5))
    @champion = @event.event_participants.find_by!(final_position: 1)
    @champion.update_columns(deck_snapshot: decks(:four_c_p).data, # rubocop:disable Rails/SkipsModelValidations
                             decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  test "each tab shows its own list and the page does not move" do
    page.driver.browser.manage.window.resize_to(1024, 560)
    visit play_metagame_path(@event.slug)
    page.execute_script("window.scrollTo(0, 120)")
    before = page.evaluate_script("window.scrollY")

    %w[top cards commanders].each do |name|
      find("[data-meta-tab=#{name}]").click
      assert_selector "[data-meta-tab=#{name}][aria-current=page]"
      assert_selector "#metagame_#{name}"
      assert_equal before, page.evaluate_script("window.scrollY"), "the page stays where it was (#{name})"
    end
  end

  test "the cards symbol opens the decklist under the cut, closes it, and opens it again after another tab" do
    visit play_metagame_path(@event.slug, tab: "top")

    2.times do
      find("a.mm-deck").click
      assert_selector "#deck_cards [data-deck-cards]"
      assert_selector "a.mm-deck[aria-expanded=true]"
      find("[data-meta-tab=commanders]").click
      assert_no_selector "[data-deck-cards]"
      find("[data-meta-tab=top]").click
      assert_selector "a.mm-deck[aria-expanded=false]"
    end
    find("a.mm-deck").click
    assert_selector "#deck_cards [data-deck-cards]"
    find("a.mm-deck").click
    assert_no_selector "[data-deck-cards]"
  end

  test "Top cut pressed again takes the open decklist away, and it opens in sight once more" do
    use_phone_viewport(height: 560)
    visit play_metagame_path(@event.slug, tab: "top")
    find("a.mm-deck").click
    assert_selector "[data-deck-cards]"
    find("[data-meta-tab=top]").click
    assert_no_selector "[data-deck-cards]"
    page.execute_script("window.scrollTo(0, 0)")

    find("a.mm-deck").click
    assert_selector "[data-deck-cards]"
    sleep 0.6
    assert_operator find("[data-deck-cards]").evaluate_script("this.getBoundingClientRect().top"), :<, 200
  end

  [[360, 780], [390, 844], [768, 1024], [1440, 900]].each do |width, height|
    test "at #{width} px nothing leaves the screen in any tab or language" do
      use_phone_viewport(width: width, height: height)
      PAGES.each do |locale, tab|
        visit play_metagame_path(@event.slug, locale: locale, tab: tab)
        assert_selector "[data-meta-list=#{tab}]"
        assert_empty page.evaluate_script(INSIDE), "#{locale} #{tab}"
        assert_empty page.evaluate_script(CUT), "#{locale} #{tab}: a tab's word is cut"
      end
    end
  end

  test "a phone: the tabs share the width, the short names, and a symbol big enough for a finger" do
    use_phone_viewport
    visit play_metagame_path(@event.slug, tab: "top")

    widths = all("[data-meta-tabs] a").map { |tab| tab.evaluate_script("this.getBoundingClientRect().width").round }
    assert_operator widths.max - widths.min, :<=, 1
    assert_operator widths.sum, :>, 340
    assert_selector "[data-meta-player]:first-child small", text: %r{Kraum / Tymna(?! the)}, visible: :visible
    size = find("a.mm-deck").evaluate_script("[this.offsetWidth, this.offsetHeight]")
    assert_operator size.min, :>=, 44
  end
end
