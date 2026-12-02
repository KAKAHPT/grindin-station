# frozen_string_literal: true

module JudgeCalls
  # What the Judge Center of one event shows: the calls waiting (oldest first), the ones a judge is on, the latest
  # ones that are over, who may take a call, and the tables of the round being played.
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

    # The round being played: the latest published one. Its results are read from this one preload.
    def round
      return @round if defined?(@round)

      @round = event.rounds.published.includes(:results).order(:number).last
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
      return [] if round.nil?

      @tables ||= round.pods.includes(POD_PRELOAD).order(:number).each { |pod| pod.association(:round).target = round }
    end
  end
end
