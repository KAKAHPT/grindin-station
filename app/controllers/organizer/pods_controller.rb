# frozen_string_literal: true

module Organizer
  class PodsController < OrganizerController
    include RoundGone

    EXTRA_TIME_STEP = 5
    CUSTOM_TIME_MAX = ::Pods::ExtraTime::MAX

    allow_roles :organizer, :judge, :scorekeeper, only: :extra_time

    # Time for one table (custom: 2, 5 or the minutes a judge typed, 1 to CUSTOM_TIME_MAX; minutes: -5 takes five back,
    # never below zero); shown on its card and to its players (the round timer stays per round; a league game's clock is
    # its own). back: "judge" returns to the Judge Center.
    def extra_time
      round = load_round
      pod = round.pods.find_by(id: params.expect(:id)) || raise(RoundGone::Error)
      step = requested_minutes
      return redirect_to(extra_time_back(round), alert: t("organizer.judge_calls.custom_time_refused")) unless step

      ::Pods::ExtraTime.give(pod, step)
      redirect_to extra_time_back(round), notice: extra_time_notice(pod)
    end

    private

    def extra_time_notice(pod)
      t("rounds.extra_time_set", table: helpers.judge_table_name(pod), minutes: pod.extra_time)
    end

    # The typed minutes when the judge typed some (nil when refused), else ±5.
    def requested_minutes
      params.key?(:custom) ? ::Pods::ExtraTime.minutes(params[:custom]) : extra_time_step
    end

    def extra_time_step
      params[:minutes].to_i.negative? ? -EXTRA_TIME_STEP : EXTRA_TIME_STEP
    end

    def extra_time_back(round)
      return helpers.judge_center_path_for(round.event) if params[:back] == "judge"

      [:organizer, round.event, round.becomes(Round)]
    end

    def load_round = round_there(staffed_event, params.expect(:round_id))
    def load_tournament = staffed_event

    # From the Judge Center, back to it: the table is not there any more.
    def to_the_round_there_is
      return super unless params[:back] == "judge" || staffed_event.is_a?(League)

      redirect_to helpers.judge_center_path_for(staffed_event), alert: t("flash.alert.table_gone")
    end
  end
end
