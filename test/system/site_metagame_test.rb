# frozen_string_literal: true

require "application_system_test_case"

# /metagame (owner's option B, 2026-12-11): on a computer the podium (2nd, 1st, 3rd) with the champions beside it;
# on a phone one column, the first place across, and nothing scrolls sideways.
class SiteMetagameTest < ApplicationSystemTestCase
  include MetagameWorld

  NAMES = ["Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy", "Kinnan, Bonder Prodigy",
           "Kraum, Ludevic's Opus / Tymna the Weaver", "Kraum, Ludevic's Opus / Tymna the Weaver",
           "Tivit, Seller of Secrets", "Sisay, Weatherlight Captain", "Magda, Brazen Outlaw"].freeze

  setup do
    clear_finished_tournaments
    finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup", commanders: NAMES)
    CommanderArt.create!(name_key: CommanderArt.key_for(NAMES.first), card_names: [NAMES.first], artists: ["A"],
                         art_urls: [], looked_up_at: Time.current, colors: %w[U G])
  end

  def box(selector)
    page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()")
  end

  def assert_no_sideways
    assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth"),
           "the page scrolls sideways"
  end

  test "computer: second, first and third side by side, the first taller, champions on the right" do
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit metagame_path

    first, second, third = %w[1 2 3].map { |place| box("[data-podium-place='#{place}']") }
    assert_operator second["left"], :<, first["left"]
    assert_operator first["left"], :<, third["left"]
    assert_operator first["height"], :>, second["height"]
    assert_operator box("[data-meta-champion]")["left"], :>, third["right"]
    assert_selector "[data-podium-place='1'] [data-meta-name]", text: "Kinnan, Bonder Prodigy"
    assert_selector "[data-meta-box]", count: 2
    assert_no_sideways
  end

  test "the whole table of commanders opens under the boxes" do
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit metagame_path

    assert_no_selector "[data-meta-all] table", visible: :visible
    find("[data-meta-all] summary").click
    assert_selector "[data-meta-all] tbody tr", count: 5
  end

  test "phone: the first place across, the others under it, champions under the commanders, no sideways scroll" do
    use_phone_viewport
    visit metagame_path

    first, second, third = %w[1 2 3].map { |place| box("[data-podium-place='#{place}']") }
    assert_operator first["width"], :>, second["width"] * 1.8
    assert_operator second["top"], :>=, first["bottom"]
    assert_in_delta second["top"], third["top"], 1
    assert_operator box("[data-meta-champion]")["top"], :>, box("[data-meta-all]")["bottom"]
    assert_no_sideways

    find("[data-meta-all] summary").click
    assert_selector "[data-meta-all] tbody tr", count: 5
    assert_no_sideways
  end
  test "a circuit's Metagame tab: the switch in the banner's corner, the same podium, no sideways scroll on a phone" do
    circuit = circuits(:standard_circuit)
    Tournament.find_by!(name: "Lisbon Cup").update_columns(circuit_id: circuit.id) # rubocop:disable Rails/SkipsModelValidations
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit circuit_path(circuit)

    hero = box("[data-circuit-hero]")
    switch = box("[data-circuit-views]")
    assert_operator switch["right"], :>, hero["right"] - 60
    assert_operator switch["top"], :<, hero["top"] + 60
    within("[data-circuit-views]") { click_on "Metagame" }

    assert_selector "[data-circuit-views] a[aria-current=page]", text: "Metagame"
    assert_selector "[data-podium-place='1'] [data-meta-name]", text: "Kinnan, Bonder Prodigy"
    assert_operator box("[data-circuit-hero]")["height"], :<, 200
    assert_no_selector "[data-site-metagame] form[data-filter-bar]"
    assert_selector "[data-meta-no-filters] [data-total=events]", visible: :visible

    use_phone_viewport
    visit metagame_circuit_path(circuit)
    assert_selector "[data-podium-place='1']"
    assert_selector "[data-meta-no-filters] [data-total=games]", visible: :visible
    assert_no_selector "[data-filter-fold-toggle]"
    assert_no_sideways
    visit circuit_path(circuit)
    assert_selector "[data-circuit-views]"
    assert_no_sideways
  end
end
