# frozen_string_literal: true

# Who asks to organise: what they are, how often and how big they play, and a few words about them.
# Nullable: requests sent before these questions have none.
class AddDetailsToWaitlistSignups < ActiveRecord::Migration[8.1]
  def change
    add_column :waitlist_signups, :kind, :string
    add_column :waitlist_signups, :events_per_month, :string
    add_column :waitlist_signups, :players_per_event, :string
    add_column :waitlist_signups, :description, :text
  end
end
