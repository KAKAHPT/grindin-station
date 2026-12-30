# frozen_string_literal: true

# A player's page on Moxfield, X, YouTube and Instagram (ProfileLinks), shown on the public profile.
class AddLinksToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :links, :jsonb, default: {}, null: false
  end
end
