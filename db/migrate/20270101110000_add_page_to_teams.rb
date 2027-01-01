# frozen_string_literal: true

# A team's public page (/teams/:slug): its own address, where it plays, a sentence about it and its links. The address
# of a team that exists is made from its name, as Team makes it for a new one.
class AddPageToTeams < ActiveRecord::Migration[8.1]
  class MigratedTeam < ActiveRecord::Base
    self.table_name = "teams"
  end

  def up
    change_table :teams, bulk: true do |t|
      t.string :slug
      t.string :location
      t.text :description
      t.jsonb :links, default: {}, null: false
    end
    MigratedTeam.reset_column_information
    fill_slugs
    change_column_null :teams, :slug, false
    add_index :teams, :slug, unique: true
  end

  def down
    change_table :teams, bulk: true do |t|
      t.remove :slug, :location, :description, :links
    end
  end

  private

  def fill_slugs
    taken = Set.new
    MigratedTeam.order(:created_at, :id).each do |team|
      base = team.name.parameterize.tr("_", "-").squeeze("-").gsub(/\A-+|-+\z/, "").presence || "team"
      slug = base
      number = 1
      slug = "#{base}-#{number += 1}" until taken.add?(slug)
      team.update_columns(slug: slug) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
