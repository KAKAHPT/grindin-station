# frozen_string_literal: true

# cEDH European Championship, phase 1 (docs/superpowers/specs/2026-12-11-euro-championship-design.md): the one
# championship and who has which role in it.
class CreateEuroBase < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one migration for the whole phase
    create_table :euro_championships, id: :uuid do |t|
      t.string :name, null: false
      t.string :season
      t.string :city
      t.string :country, limit: 2
      t.string :venue
      t.text :address
      t.decimal :latitude, precision: 9, scale: 6
      t.decimal :longitude, precision: 9, scale: 6
      t.date :starts_on
      t.date :ends_on
      t.integer :seats, null: false, default: 0
      t.text :how_to_qualify
      t.text :about
      t.jsonb :schedule, null: false, default: []
      t.timestamps
    end

    create_table :euro_roles, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true
      t.string :role, null: false
      t.string :country, limit: 2
      t.string :region
      t.references :event_organizer, type: :uuid, foreign_key: true
      t.references :parent, type: :uuid, foreign_key: { to_table: :euro_roles }
      t.integer :tickets, null: false, default: 0
      t.references :added_by, type: :uuid, foreign_key: { to_table: :users }
      t.datetime :removed_at
      t.timestamps
    end
    add_index :euro_roles, :country, unique: true, where: "removed_at IS NULL AND role = 'country_to'",
                                     name: "index_euro_roles_one_country_to"
    add_index :euro_roles, %i[user_id role], unique: true, where: "removed_at IS NULL AND role = 'final_to'",
                                             name: "index_euro_roles_one_final_per_user"
    add_index :euro_roles, %i[user_id role country], unique: true, where: "removed_at IS NULL AND country IS NOT NULL",
                                                     name: "index_euro_roles_one_per_user_and_country"
  end
end
