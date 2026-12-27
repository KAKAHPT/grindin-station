# frozen_string_literal: true

require "application_system_test_case"

# A circuit's Circuit | Metagame switch on a phone (owner, 2026-12-17): the banner stays exactly as it was, the same
# height (so the picture is not zoomed in on one tab), the same corners, the name and the switch in the same
# place; the picture stays on the screen meanwhile (owner, 2026-12-23: it blinked and changed size).
class CircuitTabsSteadyTest < ApplicationSystemTestCase
  include MetagameWorld

  HERO = <<~JS
    (() => { const hero = document.querySelector("[data-circuit-hero]"); const box = hero.getBoundingClientRect();
      const name = document.querySelector("[data-circuit-hero] .cx-name").getBoundingClientRect();
      const views = document.querySelector("[data-circuit-views]").getBoundingClientRect();
      const look = getComputedStyle(hero), art = getComputedStyle(hero.querySelector(".cx-hero-art"));
      return { top: box.top, height: box.height, width: box.width, corners: look.borderRadius, size: art.backgroundSize,
               name: [name.top, name.height, name.width], views: [views.top, views.left],
               font: getComputedStyle(hero.querySelector("h1")).fontSize,
               box: getComputedStyle(hero.querySelector(".cx-name")).backgroundColor } })()
  JS

  HERO_HEIGHT = 'document.querySelector("[data-circuit-hero]").getBoundingClientRect().height'

  TOO_LONG = ["Circuito Nacional de cEDH 2027 de Portugal", "Campeonatointernacional",
              "cEDHPortugalCircuitoNacional2027"].freeze
  PHONES = [320, 360, 390].freeze

  setup do
    clear_finished_tournaments
    finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup",
                        commanders: (["Kinnan, Bonder Prodigy"] * 3) + (["Tivit, Seller of Secrets"] * 5))
    @circuit = circuits(:standard_circuit)
    @circuit.update!(name: "Circuito de Teste 2026")
    Tournament.find_by!(name: "Lisbon Cup").update_columns(circuit_id: @circuit.id) # rubocop:disable Rails/SkipsModelValidations
    TournamentBuilder.build(players: 4, organizer: @circuit.event_organizer, state: :registration_open)
      .update_columns(circuit_id: @circuit.id, start_time: 2.weeks.from_now, end_time: 15.days.from_now) # rubocop:disable Rails/SkipsModelValidations
  end

  [390, 360].each do |width|
    test "phone #{width}: the banner is the same on the Circuit and the Metagame tab" do
      use_phone_viewport(width: width)
      visit circuit_path(@circuit)
      assert_selector "[data-circuit-views] a[aria-current=page]", text: "Circuit"
      circuit_tab = page.evaluate_script(HERO)
      assert_equal "rgba(0, 0, 0, 0)", circuit_tab["box"], "no box behind the name"
      page.execute_script("document.querySelector('.cx-hero-art').dataset.same = 'yes'")

      within("[data-circuit-views]") { click_on "Metagame" }
      assert_selector "[data-circuit-views] a[aria-current=page]", text: "Metagame"

      assert_equal circuit_tab, page.evaluate_script(HERO)
      assert_selector ".cx-hero-art[data-same=yes]", visible: :all # the same picture, not drawn again (it blinked)
    end
  end

  test "a name too long for one line stays inside the banner, clear of the switch" do
    [*PHONES, 768, 1024].each do |width|
      use_phone_viewport(width: width)
      TOO_LONG.each do |name|
        @circuit.update!(name: name)
        visit circuit_path(@circuit)
        assert_selector "[data-circuit-views]"
        assert page.evaluate_script(<<~JS), "#{name} at #{width}"
          (() => { const range = document.createRange(); range.selectNodeContents(document.querySelector(".cx-name h1"));
                   const name = range.getBoundingClientRect(), hero = document.querySelector("[data-circuit-hero]").getBoundingClientRect();
                   const views = document.querySelector("[data-circuit-views]").getBoundingClientRect();
                   return name.right <= hero.right && (name.right <= views.left || name.bottom <= views.top); })()
        JS
      end
    end
  end

  # Owner, 2026-12-27: the dates left the banner, which keeps the height it had with them on a phone.
  test "phone: without the Metagame tab the banner is still a picture, not a strip" do
    Features.switch!(:metagame, false)
    use_phone_viewport
    visit circuit_path(@circuit)
    assert_no_selector "[data-circuit-views]"
    assert_operator page.evaluate_script(HERO_HEIGHT), :>=, 93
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
