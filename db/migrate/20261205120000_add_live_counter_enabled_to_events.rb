# frozen_string_literal: true

# The organizer chooses whether My table / My round offers the live counter (Open clock); on by default.
class AddLiveCounterEnabledToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :live_counter_enabled, :boolean, default: true, null: false
  end
end
