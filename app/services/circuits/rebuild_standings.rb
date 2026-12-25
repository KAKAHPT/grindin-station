# frozen_string_literal: true

module Circuits
  # Rebuilds a circuit's standings from scratch: every finished event of the circuit, through its rules
  # (Circuits::EventPoints), each player's best X results (all when best_results is blank), plus the key that
  # separates level players (Circuits::SeatTiebreak). Replaces the rows in one
  # transaction, so finishing an event again (Reopen, a corrected result) or saving new rules never counts twice.
  class RebuildStandings
    def self.call(circuit) = new(circuit).call

    def initialize(circuit)
      @circuit = circuit
    end

    # Under a row lock on the circuit: two events finishing together (or a rules save during a finish) rebuild one
    # after the other, each from the latest rules and results.
    def call
      @circuit.with_lock do
        @rules = @circuit.rules
        @tiebreak = SeatTiebreak.call(@circuit, finished_events)
        rows = results_by_player.map { |player_id, results| row(player_id, results.sort.reverse) }
        @circuit.circuit_standings.delete_all
        CircuitStanding.insert_all!(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
      end
    end

    private

    def results_by_player
      results = Hash.new { |hash, key| hash[key] = [] }
      finished_events.each do |event|
        EventPoints.new(event, @rules).call.each { |player_id, points| results[player_id] << points }
      end
      results
    end

    def finished_events
      @finished_events ||= @circuit.events.shown_in(@circuit).where(state: Tournament.states.fetch("finished")).to_a
    end

    def row(player_id, results)
      counted = @rules.best_results ? results.first(@rules.best_results) : results
      now = Time.current
      { circuit_id: @circuit.id, player_id: player_id, points: counted.sum, events_count: results.size,
        events_counted: counted.size, best_result: results.first || 0,
        tiebreak: @tiebreak.call(player_id), created_at: now, updated_at: now }
    end
  end
end
