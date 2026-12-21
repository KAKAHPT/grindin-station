# frozen_string_literal: true

# Organizations that organize an event together with its owner (owner, 2026-12-21): invited by the owner, answered by
# the organization (pending → accepted | declined; ended when either side stops it). event_staff is the organizer
# access the acceptance gave, taken away when it ends.
class CreateEventCollaborations < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one table
    create_table :event_collaborations, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :event_organizer, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :invited_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :event_staff, type: :uuid, foreign_key: { to_table: :event_staff, on_delete: :nullify }
      t.string :state, null: false, default: "pending"
      t.boolean :give_access, null: false, default: true
      t.datetime :responded_at
      t.datetime :ended_at
      t.timestamps
      t.index %i[event_id event_organizer_id], unique: true
    end
  end
end
