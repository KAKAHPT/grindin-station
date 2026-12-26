# frozen_string_literal: true

module Organizer
  class PodsController < OrganizerController
    include RoundGone

    EXTRA_TIME_STEP = 5
    CUSTOM_TIME_MAX = 60

    allow_roles :organizer, :judge, :scorekeeper, only: :extra_time

    # +5 minutes for one table (minutes: -5 takes them back, never below zero; custom: the minutes a judge typed, 1 to
    # CUSTOM_TIME_MAX); shown on its card and to its players (the round timer stays per round; a league game's clock is
    # its own). back: "judge" returns to the Judge Center.
    def extra_time # rubocop:disable Metrics/AbcSize -- the minutes, the table and the way back
      round = load_round
      pod = round.pods.find_by(id: params.expect(:id)) || raise(RoundGone::Error)
      step = requested_minutes
      return redirect_to(extra_time_back(round), alert: t("organizer.judge_calls.custom_time_refused")) unless step

      # The table read again in turn: two people's +5 are ten minutes.
      pod.with_lock { pod.update!(extra_time: [pod.extra_time + step, 0].max) }
      redirect_to extra_time_back(round), notice: extra_time_notice(pod)
    end

    private

    def extra_time_notice(pod)
      t("rounds.extra_time_set", table: helpers.judge_table_name(pod), minutes: pod.extra_time)
    end

    # The typed minutes when the judge typed some (nil when refused), else ±5.
    def requested_minutes
      params.key?(:custom) ? custom_minutes : extra_time_step
    end

    def extra_time_step
      params[:minutes].to_i.negative? ? -EXTRA_TIME_STEP : EXTRA_TIME_STEP
    end

    # Minutes typed by hand beside +5 min (owner, 2026-12-13): a whole number from 1 to CUSTOM_TIME_MAX, else nil.
    def custom_minutes
      minutes = Integer(params[:custom].to_s, 10, exception: false)
      minutes if minutes&.between?(1, CUSTOM_TIME_MAX)
    end

    def extra_time_back(round)
      LiveBroadcasts.refresh_judge_center(round.event_id)
      # A league table's players see their extra time on the league page.
      Turbo::StreamsChannel.broadcast_refresh_later_to(round.event, :tables) if round.event.is_a?(League)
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
