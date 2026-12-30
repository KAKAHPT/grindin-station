# frozen_string_literal: true

require "application_system_test_case"

# The lines of the circuit page's boxes started at four places on a computer and five on a phone, and
# About and Standings were not level. Every line starts on the same left edge now, 16 px inside the page's margin.
class CircuitLeftEdgeTest < ApplicationSystemTestCase
  EDGES = <<~JS
    ((lines) => {
      const text = (selector) => {
        const range = document.createRange(); range.selectNodeContents(document.querySelector(selector));
        return range.getBoundingClientRect();
      };
      return { lines: Object.fromEntries(lines.map((s) => [s, Math.round(text(s).left)])),
               boardLeft: Math.round(text(".cx-board > .card-title").left),
               aboutTop: text(".cx-info > .card-title").top, boardTop: text(".cx-board > .card-title").top };
    })
  JS

  COMPUTER = [".cxp-label", ".cxp-row", ".cx-info > .card-title", "[data-circuit-description]", ".cx-period",
              ".cx-season p", ".cx-sub", ".cx-rules ul", "[data-circuit-ties]", ".cx-nextbox > .card-title",
              ".cx-nextbox .cx-ev"].freeze
  PHONE = [".cxp-row", "[data-circuit-description]", ".cx-period", ".cx-season p"].freeze

  setup do
    @circuit = circuits(:standard_circuit)
    @circuit.update!(description: "A season of stages.", starts_on: Date.new(2027, 1, 1),
                     ends_on: Date.new(2027, 6, 30))
    stage = Tournament.create!(name: "Stage 1", event_organizer: event_organizers(:standard_organizer),
                               circuit: @circuit, state: :registration_open,
                               start_time: 3.weeks.from_now, end_time: 3.weeks.from_now + 8.hours)
    EventStaff.create!(event: stage, user: users(:player_one), role: "organizer")
    EventOrganizer.create!(user: users(:player_one), name: "Lisboa cEDH")
  end

  # The page without its movement (the rules slide in), so what is measured is where things end.
  def edges(lines)
    visit circuit_path(@circuit)
    page.execute_script("document.head.insertAdjacentHTML('beforeend', " \
                        "'<style>* { animation: none !important }</style>')")
    page.evaluate_script("#{EDGES.strip}(#{lines.to_json})")
  end

  test "computer: one left edge, and About and Standings level" do
    page.current_window.resize_to(1440, 960)
    found = edges(COMPUTER)

    assert_equal [40], found["lines"].values.uniq, found["lines"].inspect
    assert_in_delta found["aboutTop"], found["boardTop"], 0.5
  end

  test "phone: one left edge, Standings too" do
    use_phone_viewport
    found = edges(PHONE)

    assert_equal [32], found["lines"].values.uniq, found["lines"].inspect
    assert_equal 32, found["boardLeft"]
  end

  test "computer: the Metagame tab is as wide as the banner over it" do
    page.current_window.resize_to(1440, 960)
    visit metagame_circuit_path(@circuit)
    sides = page.evaluate_script(<<~JS)
      ["[data-circuit-hero]", "[data-site-metagame]"].map((selector) => {
        const box = document.querySelector(selector).getBoundingClientRect();
        return [box.left, box.right];
      })
    JS
    assert_equal(*sides)
  end
end
