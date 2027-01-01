# frozen_string_literal: true

require "application_system_test_case"

# /metagame and a circuit's Metagame tab: plain lists, as wide as the leaderboards, on every screen.
class SiteMetagameTest < ApplicationSystemTestCase
  include MetagameWorld

  PAIR = "Kraum, Ludevic's Opus / Tymna the Weaver"
  NAMES = ["Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy", PAIR, PAIR,
           "Tivit, Seller of Secrets", "Sisay, Weatherlight Captain", "Magda, Brazen Outlaw"].freeze
  PAGES = %w[en pt es].product(%w[commanders winners cards]).freeze
  CUT = "[...document.querySelectorAll('[data-meta-tabs] a span')].filter((word) => " \
        "word.scrollWidth > word.clientWidth + 1 && word.clientWidth > 0).map((word) => word.textContent)"
  INSIDE = <<~JS
    [...document.querySelectorAll("[data-site-metagame] *")].filter((part) => part.checkVisibility() &&
      !part.closest(".filter-fold-panel") && (part.getBoundingClientRect().right > innerWidth + 0.5 ||
      part.getBoundingClientRect().left < 0)).map((part) => part.outerHTML.slice(0, 80))
  JS

  setup do
    clear_finished_tournaments
    @lisbon = finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup", commanders: NAMES)
    deck = { "name" => "Deck", "cards" => [{ "name" => "The One Ring" }, { "name" => "Sol Ring" }] }
    @lisbon.event_participants.first.update_columns(deck_snapshot: deck) # rubocop:disable Rails/SkipsModelValidations
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.manage.window.resize_to(1280, 960)
  end

  [[320, 568], [360, 780], [390, 844], [768, 1024], [1024, 768], [1440, 900]].each do |width, height|
    test "at #{width} px nothing leaves the screen in any tab or language" do
      use_phone_viewport(width: width, height: height)
      PAGES.each do |locale, tab|
        visit metagame_path(locale: locale, tab: tab)
        assert_selector "[data-meta-list=#{tab}]"
        assert_empty page.evaluate_script(INSIDE), "#{locale} #{tab}"
        assert_empty page.evaluate_script(CUT), "#{locale} #{tab}: a tab's word is cut"
      end
    end
  end

  test "a phone held sideways keeps room for the names" do
    use_phone_viewport(width: 667, height: 375)
    visit metagame_path

    assert_selector "[data-meta-commander] [data-win]", visible: :visible
    assert_no_selector "[data-meta-commander] [data-share]", visible: :visible
    assert_operator first("[data-meta-commander] .mm-who").evaluate_script("this.offsetWidth"), :>, 300
  end

  test "a phone: short names, decks and win rate; the sentence in place of the figures" do
    use_phone_viewport
    visit metagame_path

    assert_selector "[data-meta-line]", visible: :visible
    assert_no_selector "[data-rankings-figures]", visible: :visible
    assert_selector "[data-meta-commander]", text: %r{Kraum / Tymna(?! the)}
    within first("[data-meta-commander]") do
      assert_selector "[data-decks]", visible: :visible
      assert_selector "[data-win]", visible: :visible
      %w[share record cut].each { |column| assert_no_selector "[data-#{column}]", visible: :visible }
    end
  end

  test "a computer: every column, the figures level with the title" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit metagame_path

    assert_selector "[data-rankings-figures]", visible: :visible
    assert_no_selector "[data-meta-line]", visible: :visible
    within first("[data-meta-commander]") do
      %w[share decks record win cut].each { |column| assert_selector "[data-#{column}]", visible: :visible }
    end
  end

  test "typing a commander narrows the list in place, and a winner's row opens its tournament" do
    visit metagame_path
    fill_in "q", with: "tivit"
    assert_selector "[data-meta-commander]", count: 1

    find("[data-meta-tab=winners]").click
    assert_selector "[data-meta-winner]", count: 1
    find("[data-meta-winner]").click
    assert_current_path play_metagame_path(@lisbon.slug)
  end

  test "a circuit's tab: the same list under its banner, with no filters" do
    circuit = circuits(:standard_circuit)
    @lisbon.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit circuit_path(circuit)
    within("[data-circuit-views]") { click_on "Metagame" }

    assert_selector "[data-circuit-views] a[aria-current=page]", text: "Metagame"
    assert_selector "[data-meta-commander]:first-child", text: "Kinnan, Bonder Prodigy"
    assert_no_selector "[data-site-metagame] form[data-filter-bar]"

    use_phone_viewport(width: 360, height: 780)
    %w[commanders winners cards].each do |tab|
      visit metagame_circuit_path(circuit, tab: tab, locale: "es")
      assert_selector "[data-meta-list=#{tab}]"
      assert_empty page.evaluate_script(INSIDE), tab
    end
  end
end
