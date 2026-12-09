# frozen_string_literal: true

# Saved events (owner, 2026-12-09): a player keeps an event to follow it before registering; notified holds the
# bell notices already sent for this save (registration open, few places, date announced), so each goes once.
class CreateSavedEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_events, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true, index: false
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.string :notified, array: true, default: [], null: false
      t.timestamps
    end
    add_index :saved_events, %i[user_id event_id], unique: true
  end
end
