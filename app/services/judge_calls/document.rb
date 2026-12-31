# frozen_string_literal: true

module JudgeCalls
  # The records of the infraction document: what the Judge Center kept of an event, oldest first.
  class Document
    attr_reader :event

    def initialize(event)
      @event = event
    end

    def infractions
      @infractions ||= Infraction.where(event: event).includes(:given_by, { pod: :round }, player: :user)
        .order(:created_at, :id).to_a
    end

    def calls
      @calls ||= event.judge_calls
        .includes(:acknowledged_by, :asked_by, { pod: :round }, participant: { player: :user })
        .order(:created_at, :id).to_a
    end

    def checks = @checks ||= written(event.deck_checks)
    def notes = @notes ||= written(event.judge_notes)

    # The rounds that were played. Each game of a league is a round of its own: only those given extra time.
    def rounds
      @rounds ||=
        rounds_by_id.values.select do |round|
          round.started_at && (!round.is_a?(LeagueGameRound) || extra_tables(round).any?)
        end
    end

    def round_of(pod) = pod && rounds_by_id[pod.round_id]
    def extra_tables(round) = round.pods.select { |pod| pod.extra_time.positive? }.sort_by(&:number)
    def extra_count = rounds_by_id.values.sum { |round| extra_tables(round).size }

    # A league game's clock starts at its own table.
    def started_at(round)
      (round.pods.first&.clock_started_at if round.is_a?(LeagueGameRound)) || round.started_at
    end

    # Seconds a call waited for a judge, the judge took, and the judge's stopwatch measured. A call resolved with nobody
    # on it was both at once: it only waited.
    def waited(call) = lasted(call, call.created_at, call.acknowledged_at)

    def took(call)
      seconds = lasted(call, call.acknowledged_at, call.closed_at)
      seconds if seconds&.>=(1)
    end

    def measured(call) = lasted(call, call.timer_started_at, call.timer_stopped_at)
    def stopwatch? = calls.any? { |call| measured(call) }

    # Of the calls players made: one the staff opened usually had its judge already.
    def average_wait
      waits = calls.reject { |call| opened_by(call) }.filter_map { |call| waited(call) }
      waits.sum / waits.size if waits.any?
    end

    # Who of the staff opened the call, when no player called.
    def opened_by(call)
      call.details.find { |detail| detail["kind"] == "opened_by" }&.dig("name") unless call.participant
    end

    def head_judge = judges.find(&:head_judge)&.user
    def other_judges = judges.reject(&:head_judge).map(&:user)

    # The hours alone say when, if all of it was on the one day the header gives.
    def one_day?
      !event.date_tba? && (days - [event.start_time.to_date]).empty?
    end

    private

    def days
      times = [*[infractions, calls, checks, notes].flatten.map(&:created_at),
               *rounds.flat_map { |round| [started_at(round), round.finished_at] }].compact
      times.map(&:to_date).uniq
    end

    # A call lasts no longer than its round: one left open on a computer without internet is only closed when the event
    # comes back to the site, hours later.
    def lasted(call, from, to)
      return unless from && to

      round_end = round_of(call.pod)&.finished_at
      (round_end&.after?(from) ? [to, round_end].min : to) - from
    end

    def rounds_by_id
      @rounds_by_id ||= event.rounds.includes(:pods).order(:number, :created_at)
        .each { |round| round.association(:event).target = event }.index_by(&:id)
    end

    def written(records)
      records.includes(:user, { pod: :round }, event_participant: { player: :user }).order(:created_at, :id).to_a
    end

    def judges = @judges ||= event.event_staff.where(role: "judge").includes(:user).order(:created_at).to_a
  end
end
