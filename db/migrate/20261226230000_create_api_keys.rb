# frozen_string_literal: true

# The keys of the API (owner, 2026-12-26): who reads Grindin Station from their own site, until when and how much; and
# an organizer's request for one.
class CreateApiKeys < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- two tables and a request
    create_keys
    create_table :api_key_uses do |t| # rubocop:disable Rails/CreateTableWithTimestamps -- a count a day
      t.references :api_key, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.date :day, null: false
      t.integer :count, null: false, default: 0
      t.index %i[api_key_id day], unique: true
    end
    change_table :event_organizers, bulk: true do |t|
      t.datetime :api_asked_at
      t.datetime :api_declined_at
      t.string :api_ask_site
      t.text :api_ask_text
    end
  end

  private

  def create_keys # rubocop:disable Metrics/MethodLength -- one table
    create_table :api_keys, id: :uuid do |t|
      t.string :name, null: false
      t.string :site
      t.references :event_organizer, type: :uuid, foreign_key: { on_delete: :cascade },
                                     index: { unique: true }
      t.string :digest, index: { unique: true }
      t.string :last4
      t.datetime :made_at
      t.date :ends_on
      t.date :last_used_on
      t.datetime :revoked_at
      t.references :created_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
  end
end
