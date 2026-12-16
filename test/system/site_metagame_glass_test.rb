# frozen_string_literal: true

require "application_system_test_case"

# /metagame and a circuit's Metagame tab in the site's glass (owner approved, 2026-12-16), on every screen: the
# commander boxes, the table, the side cards and the cards list are the glass rgb(30 34 39 / 0.82), the card titles
# white over a hairline with no band, the period switch the glass switch, the folds a glass pill; on a phone the four
# totals sit in one row, figure over word.
class SiteMetagameGlassTest < ApplicationSystemTestCase
  include MetagameWorld

  GLASS = "rgba(30, 34, 39, 0.82)"
  NONE = "rgba(0, 0, 0, 0)"
  NAMES = ["Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy",
           "Kraum, Ludevic's Opus / Tymna the Weaver", "Kraum, Ludevic's Opus / Tymna the Weaver",
           "Tivit, Seller of Secrets", "Sisay, Weatherlight Captain", "Magda, Brazen Outlaw"].freeze

  setup do
    clear_finished_tournaments
    @lisbon = finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup", commanders: NAMES)
    CommanderArt.create!(name_key: CommanderArt.key_for(NAMES.first), card_names: [NAMES.first], artists: ["A"],
                         art_urls: [], looked_up_at: Time.current, colors: %w[U G])
  end

  test "computer: glass boxes, cards and table, titles with no band, the glass switch and folds" do
    use_phone_viewport(width: 1440, height: 1000)
    visit metagame_path

    assert_glass_page
  end

  test "phone: the same glass, the four totals in one row, nothing scrolls sideways" do
    use_phone_viewport
    visit metagame_path

    assert_glass_page
    totals = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-meta-totals] > span")].map((span) => Math.round(span.getBoundingClientRect().top))
    JS
    assert_equal 4, totals.size
    assert_equal 1, totals.uniq.size, "the four totals sit in one row"
    find("[data-meta-all] summary").click
    assert_selector "[data-meta-all] tbody tr", count: 5
    assert_no_sideways
  end

  test "a 360 px phone in Spanish and Portuguese: each total's word stays inside its quarter" do
    use_phone_viewport(width: 360, height: 780)
    %w[es pt].each do |locale|
      visit metagame_path(locale: locale)

      overflow = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-meta-totals] > span")].filter((span) => span.scrollWidth > span.clientWidth + 1).length
      JS
      assert_equal 0, overflow, "a total spills out of its quarter in #{locale}"
      assert_no_sideways
    end
  end

  test "a circuit's Metagame tab wears the same glass" do
    circuit = circuits(:standard_circuit)
    @lisbon.update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    use_phone_viewport
    visit metagame_circuit_path(circuit)

    assert_selector "[data-podium-place='1']"
    assert_equal GLASS, style("[data-site-metagame] .sm-box", "backgroundColor")
    assert_equal NONE, style("[data-site-metagame] .sm-card > h3", "backgroundColor")
    assert_no_sideways
  end

  private

  def assert_glass_page
    assert_selector "[data-podium-place='1']"
    %w[.sm-box .sm-card .sm-table].each do |part|
      assert_equal GLASS, style("[data-site-metagame] #{part}", "backgroundColor"), part
    end
    assert_equal NONE, style("[data-site-metagame] .sm-card > h3", "backgroundColor"), "no title band"
    assert_equal "rgba(255, 255, 255, 0.05)", style("[data-site-metagame] .seg", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.12)", style("[data-site-metagame] .seg .seg-on", "backgroundColor")
    assert_equal "rgba(255, 255, 255, 0.05)", style("[data-site-metagame] .sm-fold > summary", "backgroundColor")
  end

  def assert_no_sideways
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"),
           "the page scrolls sideways"
  end

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
