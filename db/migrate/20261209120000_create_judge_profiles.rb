# frozen_string_literal: true

# Judge profile phase 1 (2026-12-09): judges ask for the badge (judge_requests), the approved state lives on the
# user, one head judge per event, and every penalty from now on records the judge who gave it.
class CreateJudgeProfiles < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one migration for the whole phase
    create_table :judge_requests, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.string :kind, null: false
      t.string :programme
      t.string :level
      t.string :credential
      t.text :experience, null: false
      t.string :reference
      t.string :country, limit: 2
      t.string :languages
      t.boolean :accepted_conduct, null: false, default: false
      t.datetime :approved_at
      t.datetime :declined_at
      t.datetime :revoked_at
      t.references :decided_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :decline_reason
      t.timestamps
    end
    add_index :judge_requests, :user_id, unique: true, where: "approved_at IS NULL AND declined_at IS NULL",
                                         name: "index_judge_requests_one_pending"

    change_table :users, bulk: true do |t|
      t.datetime :judge_since
      t.string :judge_kind
      t.string :judge_programme
      t.string :judge_level
      t.string :judge_country, limit: 2
      t.string :judge_languages
      t.datetime :judge_verified_at
      t.boolean :judge_public, null: false, default: false
      t.boolean :judge_available, null: false, default: true
    end

    add_column :event_staff, :head_judge, :boolean, null: false, default: false
    add_index :event_staff, :event_id, unique: true, where: "head_judge", name: "index_event_staff_one_head_judge"

    add_reference :infractions, :given_by_user, type: :uuid, index: true,
                                                foreign_key: { to_table: :users, on_delete: :nullify }
  end
end
