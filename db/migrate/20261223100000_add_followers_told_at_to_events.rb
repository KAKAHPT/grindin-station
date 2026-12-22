# frozen_string_literal: true

# When the followers of its organizer were told that the event is open (Follows::NewEvent); nil: not yet.
class AddFollowersToldAtToEvents < ActiveRecord::Migration[8.1]
  def up
    add_column :events, :followers_told_at, :datetime
    # What is on the site already is not news. 0: draft.
    execute "UPDATE events SET followers_told_at = created_at " \
            "WHERE state <> 0 AND NOT unlisted AND NOT invitation_only"
  end

  def down = remove_column(:events, :followers_told_at)
end
