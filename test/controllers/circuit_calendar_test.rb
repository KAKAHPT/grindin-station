# frozen_string_literal: true

require "test_helper"

# The circuit page's calendar (2026-12-20): List · Calendar in Next events.
class CircuitCalendarTest < ActionDispatch::IntegrationTest
  setup do
    @circuit = circuits(:standard_circuit)
    @organizer = event_organizers(:standard_organizer)
    @circuit.update!(event_organizer: @organizer)
  end

  # The dates of the next events left the banner; Next events has them.
  test "the banner has no dates, on either tab" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      stage("Lisboa Winter Open", Date.new(2027, 1, 16))

      [circuit_path(@circuit), metagame_circuit_path(@circuit)].each do |path|
        get path
        assert_response :success
        assert_select "[data-circuit-hero] h1", 1
        assert_select "[data-circuit-hero] a[href^='/t/']", 0, path
      end
    end
  end

  test "Next events can turn into a month calendar whose event days link to their event" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      lisboa = stage("Lisboa Winter Open", Date.new(2027, 1, 16))
      stage("Porto Open", Date.new(2027, 1, 30))
      stage("Porto Side", Date.new(2027, 1, 30))

      get circuit_path(@circuit)

      assert_select "[data-circuit-next-events] [data-calendar-switch] button", text: "List"
      assert_select "[data-circuit-next-events] [data-calendar-switch] button", text: "Calendar"
      assert_select "[data-circuit-next-events]:not([data-calendar-view]) [data-circuit-calendar]", 1,
                    "the list shows first"
      assert_select "[data-calendar-month]", 2, "December and January"
      assert_select "[data-calendar-month][data-month='2027-01-01']:not([hidden])", 1, "opens on the next event's month"
      assert_select "[data-calendar-month][data-month='2026-12-01'][hidden]", 1
      assert_select "[data-calendar-month][data-month='2027-01-01'] a[data-calendar-day='2027-01-16'][href=?]",
                    "/t/#{lisboa.slug}", text: "16"
      assert_select "a[data-calendar-day='2027-01-30'] sup", text: "2"
      assert_select "[data-calendar-month][data-month='2027-01-01'] [data-calendar-blank]", 4, "1 Jan 2027 is a Friday"
      assert_select "[data-calendar-month][data-month='2026-12-01'] [data-calendar-today]", text: "20"
    end
  end

  test "in Portuguese" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      stage("Lisboa Winter Open", Date.new(2027, 1, 16))

      get circuit_path(@circuit, locale: "pt")

      assert_select "[data-calendar-switch] button", text: "Calendário"
      assert_select "[data-calendar-title]", text: "Janeiro 2027"
      assert_select "[data-calendar-weekdays] span", count: 7
      assert_select "[data-calendar-weekdays] span:first-child", text: "Seg"
    end
  end

  private

  def stage(name, day, state: :registration_open)
    start = Time.zone.local(day.year, day.month, day.day, 10)
    Tournament.create!(name: name, event_organizer: @organizer, circuit: @circuit, state: state,
                       start_time: start, end_time: start + 8.hours)
  end
end
