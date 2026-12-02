# frozen_string_literal: true

# Judge Center: a judge (or the owner) may silence the bell for an event's judge calls. The "unanswered" call
# status (nobody took it within five minutes) needs no column: judge_calls.status is a string.
class JudgeCenterAssignments < ActiveRecord::Migration[8.1]
  def change
    create_table :judge_call_mutes, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index %i[event_id user_id], unique: true
    end
  end
end
