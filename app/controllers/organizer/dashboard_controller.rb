# frozen_string_literal: true

module Organizer
  # Organizer mode's entrance: the counts (OrganizerSidebarHelper), the next events the viewer organizes or works,
  # and the organizer profile card.
  class DashboardController < OrganizerController
    public_actions :show

    UP_NEXT = 5
    # finished and canceled carry the same integers in Tournament's and League's state enums, so one query covers both.
    DONE_STATES = Tournament.states.values_at("finished", "canceled").freeze

    def show
      @up_next = up_next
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
