# frozen_string_literal: true

# A notice for one organizer only (owner, 2026-12-28). It goes with the account, so it can never become everybody's.
class AddRecipientToAnnouncements < ActiveRecord::Migration[8.1]
  def change
    add_reference :announcements, :recipient, type: :uuid, foreign_key: { to_table: :users, on_delete: :cascade }
  end
end
