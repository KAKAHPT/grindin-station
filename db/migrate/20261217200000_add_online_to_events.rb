# frozen_string_literal: true

# An online league (owner, 2026-12-17): played over a webcam, its page says how to join: the league's Discord server,
# the site, or another way told in the description.
class AddOnlineToEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.boolean :online, default: false, null: false
      t.string :discord_invite_url
    end
  end
end
