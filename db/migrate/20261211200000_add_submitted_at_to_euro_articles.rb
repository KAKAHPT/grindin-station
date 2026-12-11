# frozen_string_literal: true

# A TO's news article waits for a site admin's approval (owner, 2026-12-11); this is when it was sent.
class AddSubmittedAtToEuroArticles < ActiveRecord::Migration[8.1]
  def change
    add_column :euro_articles, :submitted_at, :datetime
  end
end
