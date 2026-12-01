# frozen_string_literal: true

# The organizer marks, on the circuit page, an event whose final table split by agreement (the app never records a
# draw on a cut table): the final table then gets the circuit's 2nd-4th points (Circuits::EventPoints).
class AddSplitFinalToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :split_final, :boolean, null: false, default: false
  end
end
