# frozen_string_literal: true

require "application_system_test_case"

# Circuit page, Next events on a computer (owner, 2026-12-10): the date box has room, the month and weekday sit on one
# line under the day instead of breaking onto two lines against it.
class CircuitNextEventsDateTest < ApplicationSystemTestCase
  setup do
    @circuit = circuits(:standard_circuit)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update_columns(circuit_id: @circuit.id, start_time: 5.days.from_now.change(hour: 14)) # rubocop:disable Rails/SkipsModelValidations
  end

  %w[en pt es].each do |locale|
    test "the month and weekday stay on one line under the day (#{locale})" do
      visit circuit_path(@circuit, locale: locale)
      date = find("[data-circuit-next-events] .cx-ev-d")
      day = date.find("b").evaluate_script("this.getBoundingClientRect().height")
      line = date.find("i").evaluate_script("this.getBoundingClientRect().height")

      assert_operator line, :<, 16, "month · weekday on one line"
      assert_operator day, :>=, 17
    end
  end
end
