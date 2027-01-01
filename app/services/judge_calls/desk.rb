# frozen_string_literal: true

module JudgeCalls
  # What the Judge Center of one event shows: the calls waiting (oldest first), the ones a judge is on, the latest
  # ones that are over, who may take a call, and the tables being played: a tournament's round, or a league's
  # tables in play (its games, then the cut round's tables).
  class Desk # rubocop:disable Metrics/ClassLength -- one short method per thing the page shows
    CLOSED_SHOWN = 20
    LATEST_NOTES = 8
    POD_PRELOAD = { seatings: { event_participant: WhoHelper::WHO } }.freeze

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

    # Whom a judge asks when a ruling is not settled: the head judge, else the event's owner ("organizer"); never
    # somebody who cannot sign in any more (nil with nobody left).
    def head = head_judge || [event.event_organizer.user].find { |user| signs_in?(user) }
    def head_kind = head_judge ? "head_judge" : "organizer"

    # Whether the viewer may pass this call on: a judge is on it, it was not passed on yet, and there is somebody else
    # to ask.
    def ask_head?(call, viewer)
      call.acknowledged? && !call.asked? && [nil, viewer.id, call.acknowledged_by_user_id].exclude?(head&.id)
    end

    # Whether the head judge's phone rings too.
    def head_phone?
      return @head_phone if defined?(@head_phone)

      @head_phone = Push.configured? && head.push_subscriptions.exists?
    end

    # The round being played: the latest published one. Its results are read from this one preload. A league has
    # none: each table keeps its own clock.
    def round
      return @round if defined?(@round)

      @round = event.is_a?(League) ? nil : event.rounds.published.includes(:results).order(:number).last
    end

    # A table of a round before the one being played (a league has none).
    def left_behind?(pod) = round.present? && pod.round.number < round.number

    # When a table's time ends: the round's time (a league game: from its own Start round) plus the table's extra
    # time; nil while its clock is not running, once it is over, or in a round with no clock (a tournament's final,
    # a league's last cut round).
    def ends_at(pod)
      table_round = pod.round
      start = clock_start(pod)
      return if start.nil? || table_round.finished_at || table_round.duration.nil?

      start + table_round.duration + pod.extra_time.minutes
    end

    # A league game's clock starts at its own Start round; a tournament table's with the round.
    def clock_start(pod)
      event.is_a?(League) ? pod.clock_started_at || pod.round.started_at : round&.started_at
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

    # Who is watching the table: only while it is being played (its result ends it, with nothing written) and only
    # who is a judge of the event now.
    def watching(pod) = watches.select { |mark| mark.pod_id == pod.id }

    # The table a judge is watching, or nil.
    def watch_of(judge) = watches.find { |mark| mark.user_id == judge.id }

    # A canceled event's tables are not played any more, whatever their round says.
    def playing?(pod) = !pod.finished? && !event.canceled?

    # Whether "Nobody at the table" is offered: a tournament's table whose players can report and did not yet.
    def result_missing?(pod) = views.any? && playing?(pod) && pod.round.started?

    # The mark that nobody is at the table, while its result is missing, and when its players were told (nil: nobody to
    # tell).
    def nobody(pod) = marks.find { |mark| mark.kind == "nobody" && mark.pod_id == pod.id }

    def told_at(pod)
      @told ||= JudgeMarks::Nobody.told(marks.select { |mark| mark.kind == "nobody" }.map(&:pod_id))
      @told[pod.id]
    end

    # The lists over a tournament's tables: every one of them, those without a result and those still playing on extra
    # time. A league's tables are all without one.
    def views
      @views ||=
        if event.is_a?(League)
          {}
        else
          open = pods.reject(&:finished?)
          { all: pods, open: open, extra: open & extra_pods }
        end
    end

    # The marks beside each seated player (2026-12-12): how many notes the staff wrote about them (table notes left
    # out) and the outcome of their latest deck check, by event participant id.
    def note_counts
      @note_counts ||= event.judge_notes.where.not(event_participant_id: nil).group(:event_participant_id).count
    end

    def check_outcomes
      @check_outcomes ||= event.deck_checks.order(:created_at, :id).pluck(:event_participant_id, :outcome).to_h
    end

    # The Latest notes list: the newest notes and deck checks together, newest first.
    def latest_notes
      @latest_notes ||= [event.judge_notes, event.deck_checks].flat_map do |scope|
        scope.includes(:user, { pod: :round }, event_participant: { player: :user })
          .order(created_at: :desc).limit(LATEST_NOTES).to_a
      end.sort_by(&:created_at).reverse.first(LATEST_NOTES)
    end

    private

    def watches = @watches ||= marks.select { |mark| mark.kind == "watching" && judges.include?(mark.user) }

    # What the judges said of the tables still being played, each with its table.
    def marks
      @marks ||=
        event.judge_marks.open.where(pod_id: played.keys).includes(:user).order(:created_at)
          .each { |mark| mark.association(:pod).target = played[mark.pod_id] }
    end

    def played = @played ||= tables.select { |pod| playing?(pod) }.index_by(&:id)

    def calls
      event.judge_calls.includes(:acknowledged_by, :asked_by, pod: POD_PRELOAD, participant: { player: :user })
    end

    def staff_judges = staff.map(&:user)
    def head_judge = staff.find { |row| row.head_judge && signs_in?(row.user) }&.user
    def signs_in?(user) = user.present? && !user.anonymized? && !user.blocked?

    def staff
      @staff ||= event.event_staff.where(role: Notify::STAFF_ROLES).includes(:user).order(:created_at).to_a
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
