# frozen_string_literal: true

# European Championship, news: the articles the Final TO writes for the public page. A new table.
class CreateEuroArticles < ActiveRecord::Migration[8.1]
  def change # rubocop:disable Metrics/MethodLength -- one table
    create_table :euro_articles, id: :uuid do |t|
      t.string :title, null: false
      t.string :slug, null: false
      t.text :body, null: false
      t.string :state, null: false, default: "draft"
      t.datetime :published_at
      t.references :author, type: :uuid, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
      t.index :slug, unique: true
      t.index %i[state published_at]
    end
  end
end
