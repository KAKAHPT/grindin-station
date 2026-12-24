# frozen_string_literal: true

# Grindin Station Stream Kit (module `stream_kit`): the OBS kit an admin gives an organizer. One kit is one stream.
class CreateStreamKits < ActiveRecord::Migration[8.1]
  def change
    create_kits
    create_brands
    create_docks
    create_reports
  end

  private

  def create_kits # rubocop:disable Metrics/MethodLength -- one table
    create_table :stream_kit_kits, id: :uuid do |t|
      t.references :event_organizer, type: :uuid, null: false, index: { unique: true },
                                     foreign_key: { on_delete: :cascade }
      t.references :granted_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.date :ends_on
      t.datetime :revoked_at
      # Changing it voids the link OBS has (StreamKit::Kit#overlay_token).
      t.string :overlay_key, null: false
      # What is on stream: the event opened in the dock (or the practice one) and what the dock chose.
      t.references :event, type: :uuid, foreign_key: { on_delete: :nullify }
      t.boolean :practice, null: false, default: false
      t.jsonb :state, null: false, default: {}
      t.jsonb :history, null: false, default: []
      t.integer :version, null: false, default: 0
      # What OBS last said about itself (StreamKit::LiveController#ping).
      t.jsonb :obs, null: false, default: {}
      t.datetime :obs_seen_at
      t.timestamps
    end
  end

  def create_brands # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- two tables
    # The row without an event is the organizer's own; an event's row holds only what it changes.
    create_table :stream_kit_brands, id: :uuid do |t|
      t.references :kit, type: :uuid, null: false, foreign_key: { to_table: :stream_kit_kits, on_delete: :cascade }
      t.references :event, type: :uuid, foreign_key: { on_delete: :cascade }
      t.string :name
      t.string :colour
      t.string :link
      t.string :starting_text
      t.string :break_text
      t.string :end_text
      t.string :language
      t.boolean :show_commanders # rubocop:disable Rails/ThreeStateBooleanColumn
      t.boolean :show_flags # rubocop:disable Rails/ThreeStateBooleanColumn
      t.boolean :show_photos # rubocop:disable Rails/ThreeStateBooleanColumn
      t.boolean :show_standing # rubocop:disable Rails/ThreeStateBooleanColumn
      t.timestamps
      t.index %i[kit_id event_id], unique: true, nulls_not_distinct: true
    end
    create_table :stream_kit_sponsors, id: :uuid do |t|
      t.references :kit, type: :uuid, null: false, foreign_key: { to_table: :stream_kit_kits, on_delete: :cascade }
      t.string :name, null: false
      t.integer :position, null: false, default: 0
      t.timestamps
    end
  end

  def create_docks # rubocop:disable Metrics/MethodLength -- two tables
    # A signed-in dock: it controls the stream and nothing else of the account.
    create_table :stream_kit_docks, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.references :kit, type: :uuid, foreign_key: { to_table: :stream_kit_kits, on_delete: :nullify }
      t.string :token_digest, null: false, index: { unique: true }
      t.string :name
      t.datetime :last_seen_at, null: false
      t.timestamps
    end
    # Sign in with the phone: the dock shows a code, the phone says yes.
    create_table :stream_kit_pairings, id: :uuid do |t|
      t.string :secret_digest, null: false, index: { unique: true }
      t.string :code_digest, null: false, index: { unique: true }
      t.string :device
      t.references :user, type: :uuid, foreign_key: { on_delete: :cascade }
      t.datetime :answered_at
      t.datetime :expires_at, null: false
      t.timestamps
    end
  end

  def create_reports # rubocop:disable Metrics/MethodLength -- one table
    create_table :stream_kit_reports, id: :uuid do |t|
      t.references :kit, type: :uuid, null: false, foreign_key: { to_table: :stream_kit_kits, on_delete: :cascade }
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.references :event, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.text :body
      t.jsonb :context, null: false, default: {}
      t.datetime :solved_at
      t.references :solved_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index :created_at, where: "solved_at IS NULL", name: "index_stream_kit_reports_open"
    end
  end
end
