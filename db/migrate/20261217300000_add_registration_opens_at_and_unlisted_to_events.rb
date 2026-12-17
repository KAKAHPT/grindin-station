# frozen_string_literal: true

# Registration opens at a set time (nobody registers before it, the page says when) and unlisted events (out of every
# list, the link still works) (owner, 2026-12-17).
class AddRegistrationOpensAtAndUnlistedToEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.datetime :registration_opens_at
      t.boolean :unlisted, default: false, null: false
    end
  end
end
