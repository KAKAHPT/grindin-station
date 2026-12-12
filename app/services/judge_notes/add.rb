# frozen_string_literal: true

module JudgeNotes
  # A judge writes a note about a player or a table of the event (Judge Center, 2026-12-12). The round and table
  # numbers are copied from the table, so the note still says where it happened once the table is gone. Every open
  # Judge Center of the event is refreshed. An insert only: two judges writing at once each keep their note.
  class Add
    def self.call(event:, author:, body:, participant: nil, pod: nil)
      note = event.judge_notes.create!(user: author, event_participant: participant, pod: pod, body: body,
                                       round_number: pod&.round&.number, table_number: pod&.number)
      Audit.record("judge_note_added", actor: author, subject: note, event: event,
                                       participant_id: participant&.id, pod_id: pod&.id)
      LiveBroadcasts.refresh_judge_center(event.id)
      note
    end
  end
end
