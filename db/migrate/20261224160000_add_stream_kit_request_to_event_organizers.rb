# frozen_string_literal: true

# An organizer asks for the Stream Kit on its page; a site admin gives it or answers "not now".
class AddStreamKitRequestToEventOrganizers < ActiveRecord::Migration[8.1]
  def change
    change_table :event_organizers, bulk: true do |t|
      t.datetime :stream_kit_asked_at
      t.datetime :stream_kit_declined_at
    end
  end
end
