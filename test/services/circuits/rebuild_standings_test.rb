# frozen_string_literal: true

require "test_helper"

module Circuits
  class RebuildStandingsTest < ActiveSupport::TestCase
    include CircuitEventHelper

    setup { @circuit = circuits(:standard_circuit) }

    def standing(player_id) = @circuit.circuit_standings.find_by!(player_id: player_id)

    test "best results: only the X best events count, events played are still shown" do
      @circuit.update!(points_rules: Rules::DEFAULT.merge("best_results" => 1))
      big = finished_event(players: 30, cut: 10, circuit: @circuit)
      small = finished_event(players: 30, cut: 10, circuit: @circuit)
      player = player_at(big, 1)
      small.event_participants.find_by!(player_id: player_at(small, 1))
        .update_column(:player_id, player) # rubocop:disable Rails/SkipsModelValidations
      small.event_participants.where(final_position: 1).first.update_column(:final_position, 2) # rubocop:disable Rails/SkipsModelValidations

      RebuildStandings.call(@circuit)

      row = standing(player)
      assert_equal [1000, 2, 1, 1000], [row.points.to_i, row.events_count, row.events_counted, row.best_result.to_i]
    end

    test "rebuilding again, as after a reopen or a corrected result, never counts an event twice" do
      event = finished_event(players: 30, cut: 10, circuit: @circuit)

      RebuildStandings.call(@circuit)
      first = @circuit.circuit_standings.order(:player_id).pluck(:player_id, :points, :events_count)
      RebuildStandings.call(@circuit)
      Circuits::UpdateStandingsJob.perform_now(@circuit, event)

      assert_equal first, @circuit.circuit_standings.order(:player_id).pluck(:player_id, :points, :events_count)
      assert_equal 1000, standing(player_at(event, 1)).points.to_i
    end

    test "an event that leaves the circuit takes its points with it; unfinished events give none" do
      event = finished_event(players: 30, cut: 10, circuit: @circuit)
      RebuildStandings.call(@circuit)
      assert_equal 30, @circuit.circuit_standings.count

      event.update!(circuit: nil)
      assert_equal 0, @circuit.circuit_standings.count, "leaving the circuit rebuilds it"

      ongoing = finished_event(players: 30, cut: 10, circuit: @circuit)
      ongoing.update_column(:state, Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations
      RebuildStandings.call(@circuit)
      assert_equal 0, @circuit.circuit_standings.count
    end

    test "ties: points, then best single result, then events counted" do
      @circuit.update!(points_rules: Rules::DEFAULT.merge("best_results" => nil))
      rows =
        [[100, 100, 1], [100, 60, 2], [100, 100, 2]].map.with_index do |(points, best, counted), index|
          @circuit.circuit_standings.create!(player: Player.create!(key: "p-tie-#{index}"), points: points,
                                             best_result: best, events_counted: counted)
        end

      assert_equal [rows[2], rows[0], rows[1]], @circuit.standings.to_a
    end

    test "the rebuild locks the circuit row, so two finishes at once cannot both insert" do
      finished_event(players: 8, cut: 4, circuit: @circuit)
      sql = []
      callback = ->(*, payload) { sql << payload[:sql] }

      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { RebuildStandings.call(@circuit) }

      assert(sql.any? { |query| query.include?('FROM "circuits"') && query.include?("FOR UPDATE") })
    end
  end
end
