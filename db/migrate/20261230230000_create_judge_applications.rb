# frozen_string_literal: true

# Judges apply to work an event that accepts them, and its organizer answers.
class CreateJudgeApplications < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength
    change_table :events, bulk: true do |t|
      t.boolean :accepting_judges, default: false, null: false
      t.integer :judges_wanted
      t.string :judges_offer, limit: 300
    end

    create_table :judge_applications, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :state, null: false, default: "pending"
      t.string :message, limit: 300
      t.datetime :decided_at
      t.timestamps
      t.index %i[event_id user_id], unique: true
    end
  end
end
