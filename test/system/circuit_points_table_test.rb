# frozen_string_literal: true

require "application_system_test_case"

# Circuit page, How points are given (2026-12-27): Bronze, Silver and Gold side by side in one table, still, in
# the banner's bottom right corner on a computer; on a phone it opens in a window (circuit_phone_order_test).
class CircuitPointsTableTest < ApplicationSystemTestCase
  LOCALES = %w[en pt es].freeze

  PLACE = <<~JS
    (() => {
      const box = (key) => document.querySelector(key).getBoundingClientRect();
      const table = document.querySelector("[data-circuit-tiers] .cx-tiers"), t = table.getBoundingClientRect(), cap = box(".cx-cap");
      const row = document.querySelector(".cxn .feat-row"), next = row && row.offsetParent ? row.getBoundingClientRect() : box(".cxn-mini");
      const under = document.querySelector(".cx-row").getBoundingClientRect();
      const clear = (a, b) => a.right <= b.left + 0.5 || b.right <= a.left + 0.5 || a.bottom <= b.top + 0.5 || b.bottom <= a.top + 0.5;
      return {
        inside: t.left >= 0 && t.right <= innerWidth,
        whole: [...table.querySelectorAll("th, td")].every((el) => el.scrollWidth <= el.clientWidth + 1),
        fits: table.scrollWidth <= table.clientWidth + 1,
        capAbove: cap.bottom <= t.top + 0.5,
        clearOfEvents: clear(t, next) && clear(cap, next),
        clearOfSave: clear(cap, box(".cx-acts")) && clear(t, box(".cx-acts")),
        clearOfPage: t.bottom <= under.top + 0.5,
        still: document.documentElement.scrollWidth <= document.documentElement.clientWidth,
      };
    })()
  JS

  setup do
    @circuit = Circuit.create!(name: "Liga Teste 2026", event_organizer: event_organizers(:standard_organizer))
    3.times do |n|
      TournamentBuilder.build(players: 2, organizer: @circuit.event_organizer, state: :registration_open)
        .update!(circuit: @circuit, name: "cEDH PT Nationals 2027 – Weatherlight Games & Collectibles ##{n}")
    end
  end

  test "the table is whole and clear of the events at every width, in every language" do
    [768, 1024, 1280, 1440, 1920].each do |width|
      screen(width)
      LOCALES.each do |locale|
        visit circuit_path(@circuit, locale: locale)
        assert_selector "[data-circuit-tiers] table"
        place = page.evaluate_script(PLACE)
        assert place.values.all?, "#{width} px, #{locale}: #{place.reject { |_, ok| ok }.keys}"
      end
    end
  end

  test "with four or five tiers, and long names, every tier is whole at every width" do
    names = ["Bronze", "Silver", "Gold", "Platinum", "The Invitational Weekend"]
    [4, 5].product([768, 1024, 1280, 1440], LOCALES).each do |count, width, locale|
      tiers =
        names.last(count).map.with_index do |name, n|
          { "name" => name, "min_players" => (n * 20) + 1, "first" => 100_000, "second_to_fourth" => 50_000,
            "rest_of_cut" => 20_000 }
        end
      @circuit.update!(points_rules: Circuits::Rules::DEFAULT.merge("tiers" => tiers))
      screen(width)
      visit circuit_path(@circuit, locale: locale)
      assert_selector "[data-circuit-tiers] tbody tr", count: count
      place = page.evaluate_script(PLACE)
      assert place.values.all?, "#{count} tiers, #{width} px, #{locale}: #{place.reject { |_, ok| ok }.keys}"
    end
  end

  test "with no event to come, five long names stay clear of Save and the switch, which can be pressed" do
    @circuit.events.update_all(circuit_id: nil) # rubocop:disable Rails/SkipsModelValidations
    names = ["Weekly Store Event", "Monthly Store Cup", "Regional Qualifier", "National Championship",
             "The Invitational Weekend 2027!"]
    tiers = names.map.with_index { |name, n| Circuits::Rules::DEFAULT["tiers"].first.merge("name" => name, "min_players" => (n * 20) + 1) }
    @circuit.update!(points_rules: Circuits::Rules::DEFAULT.merge("tiers" => tiers))
    [360, 768, 1024, 1440].each do |width|
      screen(width)
      visit circuit_path(@circuit)
      assert_selector ".cx-tiers-rows tbody tr", count: 5 if width >= 768
      free = page.evaluate_script(<<~JS)
        [...document.querySelectorAll(".cx-acts a")].every((link) => {
          const b = link.getBoundingClientRect();
          return link.contains(document.elementFromPoint(b.x + b.width / 2, b.y + b.height / 2));
        })
      JS
      assert free, "#{width} px"
    end
  end

  # A name of three lines cut the town under it.
  test "on a tablet a long name in Next events does not cut the line under it" do
    screen(768)
    visit circuit_path(@circuit)
    assert_selector ".cx-ev .cx-ev-m", visible: :visible, minimum: 1
    cut = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".cx-ev")].filter((row) => row.querySelector(".cx-ev-m").getBoundingClientRect().bottom > row.getBoundingClientRect().bottom).length
    JS
    assert_equal 0, cut
  end

  private

  def screen(width)
    return use_phone_viewport(width: width) if width < 640

    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: 900, deviceScaleFactor: 1, mobile: false)
  end
end
