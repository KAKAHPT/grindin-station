# frozen_string_literal: true

# A site admin keeps an organizer, or one event, off the public site (owner, 2026-12-25): somebody trying the software
# on the real site changes nothing the others see. The pages open by their link.
class AddHiddenByAdmin < ActiveRecord::Migration[8.1]
  def change
    add_column :event_organizers, :hidden_by_admin, :boolean, null: false, default: false
    add_column :events, :hidden_by_admin, :boolean, null: false, default: false
  end
end
