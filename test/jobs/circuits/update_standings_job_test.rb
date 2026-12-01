# frozen_string_literal: true

require "test_helper"

module Circuits
  class UpdateStandingsJobTest < ActiveJob::TestCase
    include CircuitEventHelper

    test "rebuilds the circuit's standings from its finished events" do
      circuit = circuits(:standard_circuit)
      event = finished_event(players: 30, cut: 10, circuit: circuit)

      Circuits::UpdateStandingsJob.perform_now(circuit, event)

      assert_equal 30, circuit.circuit_standings.count
      assert_equal 1000 + (3 * 100) + (6 * 40) + 20, circuit.circuit_standings.sum(:points).to_i
    end
  end
end
