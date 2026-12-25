# frozen_string_literal: true

module Circuits
  # One player's results in a circuit, for the standings' side panel: every finished event they placed in, oldest
  # first, with the points it paid (Circuits::EventPoints), their place, the field and the tier, and whether it is
  # one of the best X that make their standing (the same pick as Circuits::RebuildStandings; level results count the
  # older event first). Reads only.
  class PlayerResults
    Result = Struct.new(:event, :points, :position, :field, :tier, :counts)

    def self.call(circuit, player) = new(circuit, player).call

    def initialize(circuit, player)
      @circuit = circuit
      @player = player
      @rules = circuit.rules
    end

    def call
      # Each event's points are worked out on their own (its field, its cut, its final): one player's few events.
      Prosopite.pause
      results = entries.map { |entry| result(entry) }
      Prosopite.resume
      mark_best(results)
      results.sort_by { |result| result.event.start_time.to_i }
    end

    private

    # The best X count; level results count the older event first.
    def mark_best(results)
      best = results.sort_by { |result| [-result.points, result.event.start_time.to_i] }
      best = best.first(@rules.best_results) if @rules.best_results
      best.each { |result| result.counts = true }
    end

    # The player's placed entries in the circuit's finished events.
    def entries
      EventParticipant.where(player_id: @player.id).where.not(final_position: nil).preload(:event)
        .where(event_id: @circuit.events.shown_in(@circuit).where(state: Tournament.states.fetch("finished"))
          .select(:id))
    end

    def result(entry)
      points = EventPoints.new(entry.event, @rules).call
      Result.new(entry.event, points.fetch(@player.id), entry.final_position, points.size,
                 @rules.tier_for(points.size)[:name], false)
    end
  end
end
