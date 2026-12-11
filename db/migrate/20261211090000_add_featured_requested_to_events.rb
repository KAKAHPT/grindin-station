# frozen_string_literal: true

# Featured needs a site admin's approval (owner, 2026-12-11): the organizer's tick is this request. Events already
# featured keep their place, with the request marked so the organizer's box stays ticked.
class AddFeaturedRequestedToEvents < ActiveRecord::Migration[8.1]
  def up
    add_column :events, :featured_requested, :boolean, default: false, null: false
    execute "UPDATE events SET featured_requested = TRUE WHERE featured"
  end

  def down
    remove_column :events, :featured_requested
  end
end
