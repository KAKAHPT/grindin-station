# frozen_string_literal: true

require "application_system_test_case"

# The circuit's organizers line (owner, 2026-12-20): See all opens every organizer, five a row on a computer, one a
# row on a phone, and nothing scrolls sideways; Back after a profile link shows the page whole.
class CircuitPartnersLookTest < ApplicationSystemTestCase
  setup do
    @host = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @host)
    stage = Tournament.create!(name: "Stage 1", event_organizer: @host, circuit: @circuit, state: :registration_open,
                               start_time: 10.days.from_now, end_time: 10.days.from_now + 8.hours)
    9.times do |i|
      handle = "partner-club-#{i}"
      user = User.create!(name: "Partner Club #{i}", handle: handle, email_address: "#{handle}@example.com",
                          password: "password123")
      EventOrganizer.create!(user: user, name: "Partner Club #{i}")
      EventStaff.create!(event: stage, user: user, role: "organizer")
    end
  end

  test "on a computer See all opens five a row and Close shuts it" do
    page.driver.browser.manage.window.resize_to(1440, 900)
    visit circuit_path(@circuit)

    assert_selector "[data-partner-logo]", count: 10
    assert_no_selector "[data-partner-card]", visible: :visible
    find("[data-circuit-partners] summary").click

    assert_selector "[data-partner-card]", count: 10, visible: :visible
    assert_equal [5, 5], rows
    assert_selector "[data-circuit-partners] summary", text: "Close"
    find("[data-circuit-partners] summary").click
    assert_no_selector "[data-partner-card]", visible: :visible
  end

  [390, 360].each do |width|
    test "on a phone #{width} wide one a row and nothing scrolls sideways" do
      use_phone_viewport(width: width)
      visit circuit_path(@circuit, locale: "pt")
      find("[data-circuit-partners] summary").click

      assert_selector "[data-partner-card]", count: 10, visible: :visible
      assert(rows.all?(1), "one organizer a row")
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
  end

  test "Back after a profile link shows the page whole" do
    visit circuit_path(@circuit)
    find("[data-circuit-partners] summary").click
    first("a[data-partner-profile]").click
    assert_no_selector "[data-circuit-partners]"

    page.go_back
    assert_selector "[data-circuit-partners]"
    assert_selector "[data-circuit-standings]"
  end

  private

  # How many organizers sit on each row of the open list.
  def rows
    page.evaluate_script(<<~JS)
      Object.values([...document.querySelectorAll("[data-partner-card]")]
        .reduce((rows, card) => { const top = Math.round(card.getBoundingClientRect().top);
                                  rows[top] = (rows[top] || 0) + 1; return rows; }, {}))
    JS
  end
end
