# frozen_string_literal: true

# Where a person's banner sits on their profile (owner, 2026-12-27): see BannerPosition.
class AddBannerPositionToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :banner_position, :jsonb
  end
end
