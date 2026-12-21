# frozen_string_literal: true

# Every address an event had (owner, 2026-12-21): the organizer may change an event's link (events.slug), and the old
# one keeps leading to the event, so a link already shared never breaks. An old address belongs to one event only.
class CreateEventOldSlugs < ActiveRecord::Migration[8.1]
  def change
    create_table :event_old_slugs do |t|
      t.references :event, type: :uuid, null: false, foreign_key: { on_delete: :cascade }
      t.string :slug, null: false
      t.timestamps
    end
    add_index :event_old_slugs, :slug, unique: true
  end
end
