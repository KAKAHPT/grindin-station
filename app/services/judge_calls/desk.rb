# frozen_string_literal: true

module JudgeCalls
  # What the Judge Center of one event shows: the calls waiting (oldest first), the ones a judge is on, the latest
  # ones that are over, who may take a call, and the tables being played: a tournament's round, or a league's
  # tables in play (its games, then the cut round's tables).
  class Desk
    CLOSED_SHOWN = 20
    POD_PRELOAD = { seatings: { event_participant: { player: :user } } }.freeze

    attr_reader :event

    def initialize(event)
      @event = event
    end

    def waiting = @waiting ||= calls.where(status: "open").order(:created_at).to_a
    def in_progress = @in_progress ||= calls.where(status: "acknowledged").order(:acknowledged_at).to_a
    def over_calls = @over_calls ||= calls.over.order(closed_at: :desc).limit(CLOSED_SHOWN)

    # Who may take a call: the event's owner, then its staff organizers and judges.
    def judges
      @judges ||= [event.event_organizer.user, *staff_judges].compact.uniq
    end

    # The round being played: the latest published one. Its results are read from this one preload. A league has
    # none: each table keeps its own clock.
    def round
      return @round if defined?(@round)

      @round = event.is_a?(League) ? nil : event.rounds.published.includes(:results).order(:number).last
    end

    # When a table's time ends: the round's time (a league game: from its own Start round) plus the table's extra
    # time; nil while its clock is not running or once it is over.
    def ends_at(pod)
      start = event.is_a?(League) ? pod.clock_started_at || pod.round.started_at : round&.started_at
      return if start.nil? || pod.round.finished_at

      start + pod.round.duration + pod.extra_time.minutes
    end

    # The round's tables that are not in a call above.
    def pods
      called = (waiting + in_progress).filter_map(&:pod_id)
      tables.reject { |pod| called.include?(pod.id) }
    end

    # The tables still playing on extra time.
    def extra_pods
      tables.select { |pod| pod.extra_time.positive? && !pod.finished? }
    end

    private

    def calls
      event.judge_calls.includes(:acknowledged_by, pod: POD_PRELOAD, participant: { player: :user })
    end

    def staff_judges
      event.event_staff.where(role: Notify::STAFF_ROLES).includes(:user).order(:created_at).map(&:user)
    end

    def tables
      return @tables ||= league_tables if event.is_a?(League)
      return [] if round.nil?

      @tables ||= round.pods.includes(POD_PRELOAD).order(:number).each { |pod| pod.association(:round).target = round }
    end

    def league_tables
      games = event.league_tables.filled.order(:filled_at)
        .includes(pod: [{ round: :results }, POD_PRELOAD]).select(&:in_play?).map(&:pod)
      cut = LeagueCutRound.where(event: event, finished_at: nil).order(:number)
        .includes(:results, pods: POD_PRELOAD).last
      games + (cut ? cut.pods.sort_by(&:number).reject(&:finished?) : [])
    end
  end
end
