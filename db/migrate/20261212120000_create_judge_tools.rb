# frozen_string_literal: true

# Judge Center tools (2026-12-12): judges' notes about a player or a table, deck checks, and messages to the staff
# (event_messages.to_staff). Notes and checks are never edited: a record of what happened at the event.
class CreateJudgeTools < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one line per column
    create_table :judge_notes, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.references :event_participant, type: :uuid, foreign_key: { on_delete: :cascade }
      t.references :pod, type: :uuid, foreign_key: { on_delete: :nullify }
      t.integer :round_number
      t.integer :table_number
      t.text :body, null: false
      t.timestamps
      t.index %i[event_id created_at]
    end

    create_table :deck_checks, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.references :event_participant, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :pod, type: :uuid, foreign_key: { on_delete: :nullify }
      t.integer :round_number
      t.integer :table_number
      t.string :outcome, null: false
      t.text :body
      t.datetime :started_at
      t.timestamps
      t.index %i[event_id created_at]
    end

    add_column :event_messages, :to_staff, :boolean, default: false, null: false
  end
end
