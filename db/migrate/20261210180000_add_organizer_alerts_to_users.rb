# frozen_string_literal: true

# Organizer mode → Settings (owner, 2026-12-10): show the alerts on top of the dashboard, on unless turned off, and
# the kinds unticked there (new kinds show until someone unticks them).
class AddOrganizerAlertsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :organizer_alerts, :boolean, default: true, null: false
    add_column :users, :organizer_alerts_off, :string, array: true, default: [], null: false
  end
end
