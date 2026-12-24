# frozen_string_literal: true

# Emergency mode (module no_internet): which computer is running a tournament without internet, and what it sent back.
class CreateNoInternetHoldsAndUpdates < ActiveRecord::Migration[8.1]
  def change
    # Read with the event itself, so a player's page asks nothing more to know that a computer has it.
    add_column :events, :no_internet_held, :boolean, null: false, default: false

    create_holds
    create_updates
  end

  private

  def create_holds # rubocop:disable Metrics/MethodLength -- one line per column
    create_table :no_internet_holds, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.references :released_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.uuid :laptop # none when it was set from a phone
      t.integer :number, null: false
      t.datetime :taken_at, null: false
      t.datetime :last_seen_at, null: false
      t.datetime :released_at
      t.string :release_reason
      t.timestamps
      t.index %i[event_id number], unique: true
      t.index :event_id, unique: true, where: "released_at IS NULL", name: "index_no_internet_holds_one_open_per_event"
    end
  end

  # json, not jsonb: the texts are kept as they came, so their digests can be made again.
  def create_updates # rubocop:disable Metrics/AbcSize,Metrics/MethodLength -- one line per column
    create_table :no_internet_updates, id: :uuid do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.uuid :log_id, null: false
      t.integer :actions_count, null: false
      t.string :digest, null: false
      t.string :state, null: false
      t.datetime :queued_at
      t.datetime :applied_at
      t.string :site_fingerprint # of the version the person was shown
      t.json :log, null: false
      t.json :played, null: false # the tournament as it ended on the computer (NoInternet::Fingerprint.data)
      t.json :report, null: false, default: {}
      t.json :site_before # the site's version, saved before the computer's took its place
      t.timestamps
      t.index %i[event_id log_id actions_count digest], unique: true, name: "index_no_internet_updates_on_event_and_log"
      t.index :updated_at
    end
  end
end
