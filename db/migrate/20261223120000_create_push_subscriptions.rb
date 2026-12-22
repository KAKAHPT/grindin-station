# frozen_string_literal: true

# Phone notices (Web Push, owner 2026-12-22): the devices a person turned them on for.
class CreatePushSubscriptions < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one table
    create_table :push_subscriptions, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :endpoint, null: false
      t.string :p256dh, null: false
      t.string :auth, null: false
      t.string :locale, null: false, default: "en"
      t.string :device
      t.datetime :last_used_at
      t.timestamps
      t.index :endpoint, unique: true
    end
  end
end
