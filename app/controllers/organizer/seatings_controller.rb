# frozen_string_literal: true

module Organizer
  class SeatingsController < OrganizerController
    include RoundGone

    # A result belongs to who sat there: a player moved with one, or away from one, would leave a table with no winner.
    class HasResult < StandardError; end

    rescue_from(HasResult) do
      redirect_to [:organizer, load_tournament, load_tournament.rounds.find(params[:round_id]).becomes(Round)],
                  alert: t("flash.alert.swap_after_result")
    end

    allow_roles :organizer, :judge

    # In turn with whoever makes the pairings again or publishes them.
    def swap
      tournament = load_tournament
      round, seats =
        tournament.with_lock(Round::STEP_LOCK) do
          round = round_there(tournament, params[:round_id])
          [round, change_seats(load_seating(round, params[:player], params[:pod]),
                               load_seating(round, params[:with_player], params[:with_pod]))]
        end
      page = [:organizer, tournament, round.becomes(Round)]
      return redirect_to(page, alert: t("flash.alert.seating_not_found")) unless seats

      Push.seats_changed(round, seats.map(&:event_participant_id))
      StreamKit.event_changed(tournament.id)
      redirect_to page, notice: t("flash.notice.players_swapped")
    end

    private

    # The two seats, saved the other way round; nil when one of them is not there.
    def change_seats(from, to)
      return if from.nil? || to.nil?

      # The tables held, in one order, against a report sent at this moment.
      tables = Pod.where(id: [from.pod_id, to.pod_id]).order(:id).lock.to_a
      raise HasResult if tables.any?(&:pending_result) || results_at?(tables)

      to.event_participant_id, from.event_participant_id = from.event_participant_id, to.event_participant_id
      # The organiser chose these seats: no longer the fair-seating result, so its cost no longer applies.
      [to, from].each { |seating| seating.assign_attributes(assigned_by: "manual", cost: nil) }
      to.save!
      from.save!
      [to, from]
    end

    def results_at?(tables)
      seated = Seating.where(pod_id: tables.map(&:id)).select(:event_participant_id)
      Result.current.exists?(round_id: tables.first.round_id, event_participant_id: seated)
    end

    def load_tournament
      Tournament.staffed_by(current_user).find(path_tournament_id)
    end

    def load_seating(round, player_id, pod_id)
      round.seatings.find_by(event_participant_id: player_id, pod_id: pod_id)
    end
  end
end
