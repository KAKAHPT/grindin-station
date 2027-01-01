# frozen_string_literal: true

# What the judges keep about a table: who is watching it and that nobody is there (judge_marks), a call passed on to
# another judge with the ruling given, and the extra time a deck check gave.
class AddJudgeFloorTools < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :judge_marks, id: :uuid do |t|
      t.references :event, null: false, type: :uuid, index: false, foreign_key: { on_delete: :cascade }
      t.references :pod, null: false, type: :uuid, foreign_key: { on_delete: :cascade }
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :reason, limit: 30
      t.datetime :ended_at
      t.timestamps
      t.index :pod_id, unique: true, where: "kind = 'nobody' AND ended_at IS NULL",
                       name: "index_judge_marks_one_nobody_per_pod"
      t.index %i[event_id user_id], unique: true, where: "kind = 'watching' AND ended_at IS NULL",
                                    name: "index_judge_marks_one_watch_per_judge"
    end

    change_table :judge_calls, bulk: true do |t|
      t.references :asked_by_user, type: :uuid, index: false, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :asked_at
      t.string :ruling, limit: 300
      t.boolean :appeal, null: false, default: false
      t.string :ruling_outcome
    end

    add_column :deck_checks, :time_given, :integer
  end
end
