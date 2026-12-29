# frozen_string_literal: true

# Whether an event's judges see the penalties its players got in other events. Off until the organizer turns it on.
class AddShowPenaltyHistoryToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :show_penalty_history, :boolean, default: false, null: false
  end
end
