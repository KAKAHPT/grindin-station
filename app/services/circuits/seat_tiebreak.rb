# frozen_string_literal: true

module Circuits
  # What separates players level on points, best result and events counted: per player, the swiss tables played in
  # seat 4, 3, 2 and 1, then the swiss tables won from seat 4, 3, 2 and 1, then a fixed draw (the same on every
  # rebuild). Swiss rounds of the given multiplayer events only: cut seats follow the ranking, 1v1 has no seat order.
  class SeatTiebreak
    SEATS = [4, 3, 2, 1].freeze
    WON = <<~SQL.squish
      LEFT JOIN results ON results.round_id = rounds.id
        AND results.event_participant_id = seatings.event_participant_id
        AND results.superseded_by_id IS NULL AND results.type = 'Win'
    SQL

    def self.call(circuit, events) = new(circuit, events).call

    def initialize(circuit, events)
      @circuit = circuit
      @event_ids = events.reject(&:one_v_one?).map(&:id)
    end

    # A lookup: player_id → [played 4, 3, 2, 1, won 4, 3, 2, 1, draw]; a player without swiss tables gets zeros.
    def call
      counts = Hash.new { |hash, player_id| hash[player_id] = {} }
      rows.each { |player_id, seat, played, won| counts[player_id][seat] = [played, won] }
      ->(player_id) { key(counts[player_id], player_id) }
    end

    private

    def key(seats, player_id)
      SEATS.map { |seat| seats.dig(seat, 0) || 0 } + SEATS.map { |seat| seats.dig(seat, 1) || 0 } + [draw(player_id)]
    end

    def draw(player_id) = Zlib.crc32("#{@circuit.id}:#{player_id}")

    def rows
      Seating.joins(:event_participant, pod: :round).joins(WON)
        .where(rounds: { type: "SwissRound", event_id: @event_ids })
        .group("event_participants.player_id", "seatings.order")
        .pluck("event_participants.player_id", "seatings.order", Arel.sql("COUNT(*)"), Arel.sql("COUNT(results.id)"))
    end
  end
end
