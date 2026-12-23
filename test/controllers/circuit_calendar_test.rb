# frozen_string_literal: true

require "test_helper"

# The circuit page's calendar (owner, 2026-12-20): the next two dates in the banner, List · Calendar in Next events.
class CircuitCalendarTest < ActionDispatch::IntegrationTest
  setup do
    @circuit = circuits(:standard_circuit)
    @organizer = event_organizers(:standard_organizer)
    @circuit.update!(event_organizer: @organizer)
  end

  test "the banner shows the dates of the next two events, each a link to its event" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      first = stage("Lisboa Winter Open", Date.new(2027, 1, 16))
      second = stage("Porto Open", Date.new(2027, 1, 30))
      stage("Minho Cup", Date.new(2027, 2, 13))
      stage("Draft Cup", Date.new(2027, 1, 2), state: :draft)

      get circuit_path(@circuit)

      assert_select "[data-circuit-hero] [data-circuit-next-dates] a[data-next-date]", 2
      assert_select "a[data-next-date]:first-child[href=?]", "/t/#{first.slug}" do
        assert_select "b", text: "16"
      end
      assert_match(/Porto Open/, css_select("a[data-next-date][href='/t/#{second.slug}']").sole["title"])
      assert_not_includes css_select("[data-circuit-next-dates]").to_s, "Draft Cup"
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
      assert_select "[data-circuit-calendar][hidden]", 1, "the list shows first"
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
      assert_select "a[data-next-date] u", text: /jan/i
    end
  end

  test "nothing to come: no dates in the banner" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      stage("Old Cup", Date.new(2026, 10, 4))

      get circuit_path(@circuit)

      assert_select "[data-circuit-next-dates]", 0
    end
  end

  test "the Metagame view's banner has the same dates, so it keeps its size" do
    travel_to Time.zone.local(2026, 12, 20, 12) do
      stage("Lisboa Winter Open", Date.new(2027, 1, 16))

      get metagame_circuit_path(@circuit)

      assert_response :success
      assert_select "[data-circuit-hero] [data-circuit-next-dates] a[data-next-date]", 1
    end
  end

  private

  def stage(name, day, state: :registration_open)
    start = Time.zone.local(day.year, day.month, day.day, 10)
    Tournament.create!(name: name, event_organizer: @organizer, circuit: @circuit, state: state,
                       start_time: start, end_time: start + 8.hours)
  end
end
