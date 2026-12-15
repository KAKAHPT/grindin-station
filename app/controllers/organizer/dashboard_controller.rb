# frozen_string_literal: true

module Organizer
  # Organizer mode's entrance as a control panel (owner's option A, 2026-12-15): a slim bar with Create, four figures,
  # Up next (lines without pictures: List, Calendar, Week), then the activity (alerts that need the viewer, then what
  # happened: OrganizerActivity).
  class DashboardController < OrganizerController
    public_actions :show

    UP_NEXT = 5
    # finished and canceled carry the same integers in Tournament's and League's state enums, so one query covers both.
    DONE_STATES = Tournament.states.values_at("finished", "canceled").freeze

    def show
      @up_next = up_next
      # Players entered per event (waiting list and drops left out), one query for the whole list.
      @enrolled = EventParticipant.enrolled.where(event_id: @up_next.map(&:id)).group(:event_id).count
      @alerts = OrganizerAlerts.new(current_user) if current_user.organizer_alerts
      @activity = OrganizerActivity.new(current_user)
    end

    private

    # Tournaments (and leagues while the module is on) not finished or canceled, soonest first.
    def up_next
      kinds = ["Tournament"]
      kinds << "League" if Features.on?(:leagues)
      Event.where(type: kinds).staffed_by(current_user).where.not(state: DONE_STATES)
        .order(:start_time).limit(UP_NEXT).to_a
    end
  end
end
