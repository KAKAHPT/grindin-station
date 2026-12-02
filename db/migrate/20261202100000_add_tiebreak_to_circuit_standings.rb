# frozen_string_literal: true

# Circuit standings give every player their own place: after points, best result and events counted, the seats
# played and won in swiss rounds, then a fixed draw (Circuits::SeatTiebreak). Compared as one array, highest first.
class AddTiebreakToCircuitStandings < ActiveRecord::Migration[8.1]
  def up
    add_column :circuit_standings, :tiebreak, :bigint, array: true, default: [], null: false
    CircuitStanding.reset_column_information
    Circuit.find_each { |circuit| Circuits::RebuildStandings.call(circuit) }
  end

  def down
    remove_column :circuit_standings, :tiebreak
  end
end
