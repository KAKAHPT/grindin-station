# frozen_string_literal: true

# The zone an event's hours are typed and shown in (EventTimes). What exists was typed in Lisbon's, the site's.
class AddTimeZoneToEvents < ActiveRecord::Migration[8.1]
  def change = add_column(:events, :time_zone, :string, null: false, default: "Europe/Lisbon")
end
