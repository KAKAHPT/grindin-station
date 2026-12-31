# frozen_string_literal: true

# Two marks of where a row came from. An invitation sent from Organizer mode's Community page (event_invitations): its
# organizer may not know the player's e-mail. A player the staff added by typing the e-mail (event_participants): not
# registered by themselves, as those added_by_organizer, but the staff know the e-mail.
class MarkCommunityInvitationsAndEntriesByEmail < ActiveRecord::Migration[8.1]
  def change
    add_column :event_invitations, :from_community, :boolean, default: false, null: false
    add_column :event_participants, :added_by_email, :boolean, default: false, null: false
  end
end
