# frozen_string_literal: true

module Play
  # The public event page (/t/:slug): details, registration counts and, for a participant, their own entry
  # (decklist, cancel). Other players' names and decklists are not listed here.
  class EventsController < BaseController
    public_actions :show

    def show
      @enrolled_count = current_event.players_count
      @waitlist_count = current_event.event_participants.waitlist.count
      @decklist_locked = current_event.points_locked?
      @staff_role = current_user&.staff_role_for(current_event)
    end
  end
end
