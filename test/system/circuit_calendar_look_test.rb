# frozen_string_literal: true

require "application_system_test_case"

# The circuit's calendar (owner, 2026-12-20): Calendar swaps the list for a month grid moved with ‹ ›; the banner's
# dates never cover the Circuit | Metagame switch nor the name, and nothing scrolls sideways on a phone.
class CircuitCalendarLookTest < ApplicationSystemTestCase
  setup do
    @circuit = circuits(:standard_circuit)
    organizer = event_organizers(:standard_organizer)
    @circuit.update!(event_organizer: organizer)
    [[20, "Lisboa Winter Open"], [34, "Porto Open"], [62, "Minho Cup"]].each do |days, name|
      start = days.days.from_now.change(hour: 10)
      Tournament.create!(name: name, event_organizer: organizer, circuit: @circuit, state: :registration_open,
                         start_time: start, end_time: start + 8.hours)
    end
  end

  test "Calendar shows the month grid, ‹ › move between months and List brings the list back" do
    visit circuit_path(@circuit)
    box = find("[data-circuit-next-events]")
    assert_selector "[data-circuit-next-dates] a[data-next-date]", count: 2

    box.click_button "Calendar"
    assert_no_selector "[data-circuit-next-events] .cx-ev", visible: :visible
    first_title = box.find("[data-calendar-title]", visible: :visible).text
    assert_equal I18n.l(20.days.from_now.to_date.beginning_of_month, format: "%B %Y"), first_title
    assert_selector "[data-calendar-month]:not([hidden]) a[data-calendar-day]", minimum: 1

    box.find("button[aria-label='Next month']").click
    assert_no_text first_title
    box.find("button[aria-label='Previous month']").click
    assert_text first_title

    box.click_button "List"
    assert_selector "[data-circuit-next-events] .cx-ev", visible: :visible, minimum: 1
    assert_no_selector "[data-circuit-calendar]", visible: :visible
  end

  test "on a computer the banner's dates sit under the switch and clear of the name" do
    visit circuit_path(@circuit)

    assert_not overlap?("[data-circuit-next-dates]", "[data-circuit-views]")
    assert_not overlap?("[data-circuit-next-dates]", "[data-circuit-hero] h1")
  end

  [390, 360].each do |width|
    test "on a phone #{width} wide the dates sit beside the name, the calendar fits and nothing scrolls sideways" do
      use_phone_viewport(width: width)
      visit circuit_path(@circuit, locale: "pt")

      assert_not overlap?("[data-circuit-next-dates]", "[data-circuit-hero] h1")
      assert_not overlap?("[data-circuit-next-dates]", "[data-circuit-views]")
      find("[data-circuit-next-events]").click_button "Calendário"
      assert_selector "[data-circuit-calendar]", visible: :visible
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
  end

  private

  def overlap?(one, other)
    page.evaluate_script(<<~JS)
      (() => { const a = document.querySelector(#{one.to_json}).getBoundingClientRect()
               const b = document.querySelector(#{other.to_json}).getBoundingClientRect()
               return a.left < b.right && b.left < a.right && a.top < b.bottom && b.top < a.bottom })()
    JS
  end
end
