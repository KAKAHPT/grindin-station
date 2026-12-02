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

    test "level players: more swiss tables in seat 4, 3, 2, 1, then wins from those seats, then a fixed draw" do
      event = finished_event(players: 8, cut: 4, circuit: @circuit)
      a, b, c, d, e, f, g, h = event.event_participants.order(:created_at, :id).to_a
      event.rounds.where(type: "SwissRound").destroy_all
      swiss(event, 1, [[a, b, c, d], [e, f, g, h]], winners: [d, e])
      swiss(event, 2, [[d, c, b, a], [h, g, f, e]], winners: [d, f])

      RebuildStandings.call(@circuit)

      key = ->(participant) { standing(participant.player_id).tiebreak }
      assert_equal [1, 0, 0, 1, 1, 0, 0, 1], key.call(d).first(8), "seat 4 then seat 1, won both; the cut is left out"
      assert_equal [1, 0, 0, 1, 0, 0, 0, 0], key.call(a).first(8)
      assert_equal [0, 1, 1, 0, 0, 1, 0, 0], key.call(f).first(8)
      assert_equal key.call(d), key.call(d).tap { RebuildStandings.call(@circuit) }, "the draw never changes"

      level = [a, d, e, h].map { |participant| standing(participant.player_id) }
      level.each { |row| row.update_columns(points: 1, best_result: 1, events_counted: 1) } # rubocop:disable Rails/SkipsModelValidations
      ranked = @circuit.standings.where(id: level.map(&:id)).map(&:player_id)
      assert_equal d.player_id, ranked.first, "same seats as a, but d won from seat 4"
      assert_equal 4, ranked.uniq.size
    end

    test "the rebuild locks the circuit row, so two finishes at once cannot both insert" do
      finished_event(players: 8, cut: 4, circuit: @circuit)
      sql = []
      callback = ->(*, payload) { sql << payload[:sql] }

      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { RebuildStandings.call(@circuit) }

      assert(sql.any? { |query| query.include?('FROM "circuits"') && query.include?("FOR UPDATE") })
    end

    private

    def swiss(event, number, tables, winners:)
      SwissRound.insert({ event_id: event.id, number: number, created_at: Time.current, updated_at: Time.current }) # rubocop:disable Rails/SkipsModelValidations
      round = event.rounds.find_by!(number: number)
      tables.each.with_index(1) do |players, table|
        seat(round, table, players)
        players.each do |player|
          (winners.include?(player) ? Win : Loss).create!(round: round, event_participant: player)
        end
      end
    end
  end
end
