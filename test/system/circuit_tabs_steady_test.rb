# frozen_string_literal: true

require "application_system_test_case"

# A circuit's Circuit | Metagame switch on a phone (owner, 2026-12-17): the banner stays exactly as it was, the same
# height (so the picture is not zoomed in on one tab), the same corners, the name and the switch in the same place.
class CircuitTabsSteadyTest < ApplicationSystemTestCase
  include MetagameWorld

  HERO = <<~JS
    (() => { const hero = document.querySelector("[data-circuit-hero]"); const box = hero.getBoundingClientRect();
      const name = document.querySelector("[data-circuit-hero] .cx-name").getBoundingClientRect();
      const views = document.querySelector("[data-circuit-views]").getBoundingClientRect();
      const look = getComputedStyle(hero);
      return { top: box.top, height: box.height, width: box.width, corners: look.borderRadius, size: look.backgroundSize,
               name: [name.top, name.height], views: [views.top, views.left] } })()
  JS

  setup do
    clear_finished_tournaments
    finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup",
                        commanders: (["Kinnan, Bonder Prodigy"] * 3) + (["Tivit, Seller of Secrets"] * 5))
    @circuit = circuits(:standard_circuit)
    Tournament.find_by!(name: "Lisbon Cup").update_columns(circuit_id: @circuit.id) # rubocop:disable Rails/SkipsModelValidations
  end

  [390, 360].each do |width|
    test "phone #{width}: the banner is the same on the Circuit and the Metagame tab" do
      use_phone_viewport(width: width)
      visit circuit_path(@circuit)
      assert_selector "[data-circuit-views] a[aria-current=page]", text: "Circuit"
      circuit_tab = page.evaluate_script(HERO)

      within("[data-circuit-views]") { click_on "Metagame" }
      assert_selector "[data-circuit-views] a[aria-current=page]", text: "Metagame"

      assert_equal circuit_tab, page.evaluate_script(HERO)
    end
  end

  test "a computer keeps the Metagame tab's short banner" do
    page.driver.browser.manage.window.resize_to(1440, 1000)
    visit circuit_path(@circuit)
    tall = page.evaluate_script(HERO)["height"]
    within("[data-circuit-views]") { click_on "Metagame" }
    assert_selector "[data-circuit-views] a[aria-current=page]", text: "Metagame"

    assert_operator page.evaluate_script(HERO)["height"], :<, tall - 200
  end
end
