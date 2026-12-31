# frozen_string_literal: true

# Whether an event takes proxies, how many of them, and its policy in words.
class AddProxiesToEvents < ActiveRecord::Migration[8.1]
  def change
    change_table :events, bulk: true do |t|
      t.boolean :proxy_friendly, default: false, null: false
      t.string :proxies, default: "full", null: false
      t.string :proxy_policy, limit: 500
    end
  end
end
