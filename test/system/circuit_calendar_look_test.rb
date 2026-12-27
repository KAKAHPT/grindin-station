# frozen_string_literal: true

require "application_system_test_case"

# The circuit's calendar (owner, 2026-12-20): Calendar swaps the list for a month grid moved with ‹ ›, and nothing
# scrolls sideways on a phone.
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

  [390, 360].each do |width|
    test "on a phone #{width} wide the calendar fits and nothing scrolls sideways" do
      use_phone_viewport(width: width)
      visit circuit_path(@circuit, locale: "pt")

      find("[data-circuit-next-events]").click_button "Calendário"
      assert_selector "[data-circuit-calendar]", visible: :visible
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
  end
end
