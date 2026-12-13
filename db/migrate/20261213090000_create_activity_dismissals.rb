# frozen_string_literal: true

# What happened on Organizer mode's dashboard can be cleared (owner, 2026-12-13): a line's X or Dismiss all leaves a
# row here (the line's key, or "all") and the list only shows what happened after it. Rows older than a day are
# useless (the list covers a day) and are cleared when a new one is written.
class CreateActivityDismissals < ActiveRecord::Migration[8.1]
  def change
    create_table :activity_dismissals do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.string :key, null: false
      t.datetime :dismissed_at, null: false
      t.timestamps
    end
    add_index :activity_dismissals, %i[user_id key], unique: true
  end
end
