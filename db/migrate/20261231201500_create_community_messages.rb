# frozen_string_literal: true

# Organizer mode's Community page: a message an organizer sends to people who played their tournaments, and whether an
# account takes such messages and invitations.
class CreateCommunityMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :community_messages, id: :uuid do |t|
      t.references :event_organizer, type: :uuid, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, type: :uuid, foreign_key: { on_delete: :nullify }
      t.string :body, limit: 300, null: false
      t.integer :recipients_count, null: false, default: 0
      t.timestamps
      t.index %i[event_organizer_id created_at]
    end

    add_column :users, :organizer_messages, :boolean, default: true, null: false
  end
end
