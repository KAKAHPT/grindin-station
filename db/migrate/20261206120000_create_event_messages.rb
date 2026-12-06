# frozen_string_literal: true

# A message the staff sends to every player of an event; each player gets it as a notification.
class CreateEventMessages < ActiveRecord::Migration[8.1]
  def change
    create_table :event_messages, id: :uuid do |t|
      t.references :event, null: false, foreign_key: true, type: :uuid
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :body, null: false, limit: 300
      t.timestamps
    end
  end
end
