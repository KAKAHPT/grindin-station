# frozen_string_literal: true

class CircuitStanding < ApplicationRecord
  belongs_to :circuit
  belongs_to :player

  # Ties: the best single event result, then more events counted (Circuits::RebuildStandings fills both).
  scope :ranked, -> { order(points: :desc, best_result: :desc, events_counted: :desc) }
  scope :for_circuit, ->(circuit) { where(circuit: circuit) }

  validates :circuit_id, uniqueness: { scope: :player_id }
end
