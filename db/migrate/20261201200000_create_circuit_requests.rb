# frozen_string_literal: true

# Circuits open to other organizers: the owner switches accepts_requests on; another organizer's event asks to join
# (circuit_requests) and the owner approves or declines.
class CreateCircuitRequests < ActiveRecord::Migration[8.1]
  def change
    add_column :circuits, :accepts_requests, :boolean, default: false, null: false
    create_requests
    add_index :circuit_requests, :event_id, unique: true, where: "status = 'pending'",
                                            name: "index_circuit_requests_one_pending_per_event"
  end

  private

  def create_requests
    create_table :circuit_requests, id: :uuid do |t|
      t.references :circuit, type: :uuid, null: false, foreign_key: true
      t.references :event, type: :uuid, null: false, foreign_key: true
      t.references :requested_by, type: :uuid, null: false, foreign_key: { to_table: :users }
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users }
      t.string :status, null: false, default: "pending"
      t.datetime :decided_at
      t.timestamps
    end
  end
end
