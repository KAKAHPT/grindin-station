# frozen_string_literal: true

# Accessibility: a player who must stay at one table for the Swiss rounds. Pairing is untouched; the table the
# player lands on trades numbers with the fixed one.
class AddFixedTableToEventParticipants < ActiveRecord::Migration[8.1]
  def change
    add_column :event_participants, :fixed_table, :integer
    add_index :event_participants, %i[event_id fixed_table], unique: true, where: "fixed_table IS NOT NULL"
  end
end
