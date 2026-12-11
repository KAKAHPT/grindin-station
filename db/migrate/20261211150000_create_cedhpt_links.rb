# frozen_string_literal: true

# cedhpt.com link (owner, 2026-12-11): a player links their Grindin Station account to their cedhpt.com player
# profile. Only digests are stored: nonce_digest while the link waits to be claimed by cedhpt.com's server (10
# minutes), then token_digest, the key cedhpt.com reads this player's results with. One link per account.
class CreateCedhptLinks < ActiveRecord::Migration[8.1]
  def change
    create_table :cedhpt_links, id: :uuid do |t|
      t.references :user, type: :uuid, null: false, foreign_key: true, index: { unique: true }
      t.string :nonce_digest, index: { unique: true }
      t.string :token_digest, index: { unique: true }
      t.string :cedhpt_name, limit: 100
      t.datetime :confirmed_at, null: false
      t.datetime :claimed_at
      t.timestamps
    end
  end
end
