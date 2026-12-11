# frozen_string_literal: true

# cEDH European Championship, phase 2 (docs/superpowers/specs/2026-12-11-euro-championship-design.md): the tickets
# each country has, the tournaments asked into the circuit and the notes that travel with every request.
class CreateEuroEvents < ActiveRecord::Migration[8.1]
  LIVE = "state IN ('with_country', 'with_final', 'accepted', 'sent_back')"

  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one migration for the whole phase
    create_table :euro_country_pools, id: :uuid do |t|
      t.string :country, limit: 2, null: false, index: { unique: true }
      t.integer :tickets, null: false, default: 0
      t.timestamps
    end

    create_table :euro_events, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :role, type: :uuid, null: false, foreign_key: { to_table: :euro_roles }
      t.string :country, limit: 2, null: false
      t.integer :tickets_asked, null: false
      t.integer :tickets, null: false
      t.string :state, null: false
      t.datetime :state_since, null: false
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :euro_events, :event_id
    add_index :euro_events, :event_id, unique: true, where: LIVE, name: "index_euro_events_one_live_per_event"
    add_index :euro_events, %i[state state_since]

    create_table :euro_messages, id: :uuid do |t|
      t.references :subject, type: :uuid, polymorphic: true, null: false
      t.references :author, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :role_kind, null: false
      t.string :role_place
      t.string :kind, null: false
      t.text :body
      t.datetime :created_at, null: false
    end
  end
end
