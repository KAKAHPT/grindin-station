# frozen_string_literal: true

module Organizer
  class PodsController < OrganizerController
    EXTRA_TIME_STEP = 5

    allow_roles :organizer, :judge, :scorekeeper, only: :extra_time

    # +5 minutes for one table (minutes: -5 takes them back, never below zero); shown on its card and to its
    # players (the round timer stays per round). back: "judge" returns to the Judge Center.
    def extra_time
      round = load_round
      pod = round.pods.find params.expect(:id)
      pod.update!(extra_time: [pod.extra_time + extra_time_step, 0].max)
      redirect_to extra_time_back(round), notice: t("rounds.extra_time_set", table: pod.number, minutes: pod.extra_time)
    end

    private

    def extra_time_step
      params[:minutes].to_i.negative? ? -EXTRA_TIME_STEP : EXTRA_TIME_STEP
    end

    def extra_time_back(round)
      LiveBroadcasts.refresh_judge_center(round.event_id)
      return organizer_tournament_judge_calls_path(round.event_id) if params[:back] == "judge"

      [:organizer, round.event, round.becomes(Round)]
    end

    def load_round
      Tournament.staffed_by(current_user).find(params.expect(:tournament_id)).rounds.find(params.expect(:round_id))
    end
  end
end
