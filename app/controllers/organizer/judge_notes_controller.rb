# frozen_string_literal: true

module Organizer
  # Writes a judge's note about a player (back to their sheet) or a table (back to the table's sheet). The player and
  # the table are looked up inside the event (404 otherwise). An empty or too long note draws the sheet again.
  class JudgeNotesController < OrganizerController
    include JudgeTools

    layout :modal_layout
    allow_roles :organizer, :judge

    def create
      event = staffed_event
      participant, pod = subject_in(event)

      add(event, participant, pod)
      redirect_to sheet_path(event, participant, pod), status: :see_other
    rescue ActiveRecord::RecordInvalid => e
      redraw(event, participant, pod, e.record)
    end

    private

    def note_params
      @note_params ||= params.expect(note: %i[body event_participant_id pod_id])
    end

    # The player and the table the note is about, found inside the event; one of them at least.
    def subject_in(event)
      participant = find_in(event.event_participants, note_params[:event_participant_id])
      pod = find_in(event.pods, note_params[:pod_id])
      raise ActiveRecord::RecordNotFound if participant.nil? && pod.nil?

      [participant, pod]
    end

    def add(event, participant, pod)
      JudgeNotes::Add.call(event: event, author: current_user, participant: participant, pod: pod,
                           body: note_params[:body])
    end

    def sheet_path(event, participant, pod)
      return helpers.table_sheet_path_for(event, pod) if participant.nil?

      helpers.judge_sheet_path_for(event, participant, pod_id: pod&.id)
    end

    def redraw(event, participant, pod, note)
      participant ? load_sheet(event, participant, pod: pod, note: note) : load_table(event, pod, note: note)
      render(participant ? "organizer/judge_sheets/show" : "organizer/table_sheets/show",
             status: :unprocessable_content)
    end
  end
end
