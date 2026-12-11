# frozen_string_literal: true

# European Championship, winning tickets: requests for more tickets, the tickets players win, and the requests to
# replace or release a qualified player. All new tables.
class CreateEuroTickets < ActiveRecord::Migration[8.1]
  OPEN = "state IN ('with_country', 'with_final')"

  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one migration for the whole phase
    create_table :euro_ticket_requests, id: :uuid do |t|
      t.references :euro_event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :role, type: :uuid, null: false, foreign_key: { to_table: :euro_roles }
      t.integer :amount_asked, null: false
      t.integer :amount, null: false
      t.string :state, null: false
      t.datetime :state_since, null: false
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index :euro_event_id, unique: true, where: OPEN, name: "index_euro_ticket_requests_one_open_per_event"
      t.index :euro_event_id
      t.index %i[state state_since]
    end

    create_table :euro_tickets, id: :uuid do |t|
      t.references :euro_event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :player, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :event_participant, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :state, null: false
      t.references :given_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :approved_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :approved_at
      t.references :paid_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :paid_at
      t.timestamps
      t.index :player_id, unique: true, where: "state IN ('given', 'approved')",
                          name: "index_euro_tickets_one_live_per_player"
      t.index :player_id
      t.index %i[state approved_at]
    end

    create_table :euro_ticket_changes, id: :uuid do |t|
      t.references :ticket, type: :uuid, null: false, foreign_key: { to_table: :euro_tickets, on_delete: :cascade },
                            index: false
      t.references :role, type: :uuid, null: false, foreign_key: { to_table: :euro_roles }
      t.string :kind, null: false
      t.references :new_participant, type: :uuid, foreign_key: { to_table: :event_participants, on_delete: :nullify }
      t.references :new_ticket, type: :uuid, foreign_key: { to_table: :euro_tickets, on_delete: :nullify }
      t.string :state, null: false
      t.datetime :state_since, null: false
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index :ticket_id, unique: true, where: OPEN, name: "index_euro_ticket_changes_one_open_per_ticket"
      t.index :ticket_id
      t.index %i[state state_since]
    end
  end
end
