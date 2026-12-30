# frozen_string_literal: true

# When the event's address was last looked for on the map, found or not (Events::LocateMissingJob asks once).
class AddLocationLookedAtToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :location_looked_at, :datetime
  end
end
