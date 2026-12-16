# frozen_string_literal: true

# Road to the cEDH European Championship (owner, 2026-12-16): an organizer marks a cEDH tournament as a qualifier
# with its number of tickets and, after the end, who holds them; Grindin gives the empty ones after seven days.
class CreateRoadToEuro < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- six columns and a table
    change_table :events, bulk: true do |t|
      t.integer :road_ticket_count
      t.boolean :road_excluded, default: false, null: false
      t.datetime :road_due_at
      t.datetime :road_notified_at
      t.datetime :road_auto_given_at
      t.uuid :road_passed_over_ids, array: true, default: [], null: false
    end
    add_index :events, :road_ticket_count, where: "road_ticket_count IS NOT NULL"

    create_table :road_tickets, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :event_participant, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.integer :number, null: false
      t.references :given_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :road_tickets, %i[event_id number], unique: true
    add_index :road_tickets, %i[event_id event_participant_id], unique: true
  end
end
