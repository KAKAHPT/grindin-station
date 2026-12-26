# frozen_string_literal: true

# What the site admins tell everybody (owner, 2026-12-26): a notice under the bell, or a strip at the top of the site
# from one hour to another.
class CreateAnnouncements < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one table
    create_table :announcements, id: :uuid do |t|
      t.string :place, null: false
      t.string :audience, null: false
      t.string :kind
      t.text :body_en, null: false
      t.text :body_pt
      t.text :body_es
      t.string :link
      t.datetime :starts_at
      t.datetime :ends_at
      t.datetime :taken_down_at
      t.integer :recipients_count
      t.references :sent_by, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
  end
end
