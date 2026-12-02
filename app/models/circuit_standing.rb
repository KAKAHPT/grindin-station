# frozen_string_literal: true

class CircuitStanding < ApplicationRecord
  belongs_to :circuit
  belongs_to :player

  # Ties: the best single event result, then more events counted, then the seats played and won and a fixed draw
  # (tiebreak, from Circuits::SeatTiebreak), so every player has their own place.
  scope :ranked, -> { order(points: :desc, best_result: :desc, events_counted: :desc, tiebreak: :desc) }

  def rank_key = [points, best_result, events_counted, tiebreak]
  scope :for_circuit, ->(circuit) { where(circuit: circuit) }

  validates :circuit_id, uniqueness: { scope: :player_id }
end
