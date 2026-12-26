# frozen_string_literal: true

module Play
  # Player-facing pages of one event (/t/:slug): only an enrolled, not eliminated participant gets in,
  # except for the actions declared with `public_actions`, open to anyone (current_participant may be nil).
  class BaseController < ApplicationController
    include PublicEvent

    layout "play"

    before_action :load_event
    before_action :load_participant

    # Open to visitors: no login, no participant required (the signed-in user's participant is still loaded).
    def self.public_actions(*actions)
      allow_unauthenticated_access(only: actions)
      skip_before_action :load_participant, only: actions
      before_action :find_participant, only: actions
    end

    helper_method :current_participant, :current_event, :current_round, :judge_called?

    rescue_from Results::NotAllowed do |e|
      redirect_to my_table_path, alert: t("results.not_allowed.#{e.message}")
    end

    private

    attr_reader :current_participant, :current_event

    def load_event
      @current_event = find_public_event!
    end

    # A player of the event who is out of it (knocked out, dropped, or the event over) is told so and sent to the
    # standings, where their results are; anyone else is told only players get in.
    def load_participant
      find_participant
      return if @current_participant&.my_table_open?

      locale = params[:locale]
      if @current_participant&.ranked?
        redirect_to play_standings_path(current_event.slug, locale: locale), bell_notice: t("play.no_longer_playing")
      else
        redirect_to play_event_path(current_event.slug, locale: locale), bell_notice: t("play.not_a_participant")
      end
    end

    # The signed-in user's participant in the event, in any state, or nil.
    def find_participant
      player = current_user&.player
      @current_participant = player && current_event.event_participants.find_by(player: player)
    end

    # The latest published round, or nil before pairings are out.
    def current_round
      @current_round ||= current_event.rounds.where(published: true).order(number: :desc).first
    end

    # The participant's pod in the current round, or nil (no round yet, or a bye).
    def current_pod
      return unless current_round

      @current_pod ||= current_round.pods.joins(:seatings)
        .find_by(seatings: { event_participant_id: current_participant.id })
    end

    # An open or acknowledged call already stands for the current pod (or, without one, for the player).
    def judge_called?
      return current_pod.open_judge_call? if current_pod

      JudgeCall.open_or_acknowledged.exists?(event: current_event, participant: current_participant, pod: nil)
    end

    # Back to the address the button was pressed on, with or without its language: the same address is refreshed in
    # place, any other is a new page from its top.
    def my_table_path
      play_me_path(current_event.slug, locale: request.referer ? referer_locale : params[:locale])
    end

    def referer_locale
      available_locale(Rack::Utils.parse_query(URI.parse(request.referer).query)["locale"])
    rescue URI::InvalidURIError
      nil
    end

    # A pod from the URL, only when it is the participant's own pod this round. A page left on an earlier round is told
    # so instead of answering "not found", and so is one left on a table of a round that was undone.
    def requested_pod
      id = params[:pod_id]
      return current_pod if current_pod && current_pod.id == id
      raise Results::NotAllowed, "round_closed" if current_participant.pods.exists?(id: id)
      raise Results::NotAllowed, "table_gone" unless Pod.exists?(id: id)

      raise ActiveRecord::RecordNotFound
    end
  end
end
