# frozen_string_literal: true

# Whether the event's pages offer "My table" to the viewer (header button, phone menu): only to a player still in
# a running event (EventParticipant#my_table_open?), asked once per page.
module MyTableHelper
  def my_table_link?(participant)
    return false unless participant

    links = (Current.my_table_links ||= {})
    links.fetch(participant.id) { links[participant.id] = participant.my_table_open? }
  end
end
