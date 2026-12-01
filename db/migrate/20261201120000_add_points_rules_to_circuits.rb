# frozen_string_literal: true

# Each circuit's points rules (Circuits::Rules), starting from cEDH PT Nationals 2026; the standings keep how many
# events counted (best X) and the best single result (tie order).
class AddPointsRulesToCircuits < ActiveRecord::Migration[8.1]
  DEFAULT = {
    "mode" => "by_size",
    "tiers" => [
      { "name" => "Bronze", "min_players" => 1, "first" => 1000, "second_to_fourth" => 50, "rest_of_cut" => 20 },
      { "name" => "Silver", "min_players" => 25, "first" => 1000, "second_to_fourth" => 100, "rest_of_cut" => 40 },
      { "name" => "Gold", "min_players" => 40, "first" => 1000, "second_to_fourth" => 200, "rest_of_cut" => 80 }
    ],
    "participation" => 1,
    "best_results" => 3,
    "split_final" => true
  }.freeze

  def change
    add_column :circuits, :points_rules, :jsonb, null: false, default: DEFAULT
    add_column :circuit_standings, :events_counted, :integer, null: false, default: 0
    add_column :circuit_standings, :best_result, :decimal, precision: 10, scale: 2, null: false, default: 0
  end
end
