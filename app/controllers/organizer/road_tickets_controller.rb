# frozen_string_literal: true

module Organizer
  # The holders card on a Road to Euro qualifier's Settings tab (owner, 2026-12-16): the event's organizers pick who
  # got each ticket. Behind the road module (route constraint).
  class RoadTicketsController < OrganizerController
    allow_roles :organizer

    def update
      tournament = Tournament.staffed_by(current_user).find(params.expect(:id))
      Road::Tickets::Save.call(event: tournament, holders: holders_params(tournament), by: current_user, seen: seen)
      redirect_to back_to(tournament), notice: t("road.holders.saved")
    rescue Road::Tickets::Refused => e
      redirect_to back_to(tournament), alert: t("road.holders.refused.#{e.reason}")
    end

    private

    # One value per ticket number, "1" to the count; anything else is left out.
    def holders_params(tournament)
      numbers = (1..tournament.road_ticket_count.to_i).map(&:to_s)
      params.fetch(:holders, {}).permit(*numbers).to_h
    end

    # The card's mark of Grindin's pick when it was drawn (Road::Tickets.seen_mark); nil when the form had none.
    def seen = params[:seen]&.to_s

    def back_to(tournament) = edit_organizer_tournament_path(tournament, anchor: "road-tickets")
  end
end
