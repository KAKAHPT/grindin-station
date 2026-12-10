# frozen_string_literal: true

# Whether the event's pages offer "My table" to the viewer (header button, phone menu): only to a player still in
# a running event (EventParticipant#my_table_open?), asked once per page.
module MyTableHelper
  def my_table_link?(participant)
    return false unless participant

    @my_table_link ||= {}
    @my_table_link.fetch(participant.id) { @my_table_link[participant.id] = participant.my_table_open? }
  end
end
