# frozen_string_literal: true

# A personal account that runs events through a separate organizer account: its profile links to that organizer.
class AddOrganizesAsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_reference :users, :organizes_as, type: :uuid, null: true, index: true,
                                         foreign_key: { to_table: :event_organizers, on_delete: :nullify }
  end
end
