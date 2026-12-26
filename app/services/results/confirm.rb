# frozen_string_literal: true

module Results
  # A seated player confirms the pod's pending result. Once enough players have (two for "one",
  # everyone of the pod still in the event, and at least two, for "all") it is applied; the reporter and
  # confirmations stay for audit.
  class Confirm
    def self.call(pod:, participant:)
      new(pod: pod, participant: participant).call
    end

    # A player left the event: the table that waited only for them closes with what the others confirmed
    # (Registrations::Drop). Not while a computer's own rounds are written on the site: it never saw the report, and
    # its log says how the table ended.
    def self.after_drop(participant)
      return if NoInternet::Quiet.on?

      pod = Pod.joins(:round, :seatings).find_by(rounds: { published: true, finished_at: nil },
                                                 seatings: { event_participant_id: participant.id })
      new(pod: pod, participant: participant).settle if pod&.pending_result
    end

    def initialize(pod:, participant:)
      @pod = pod
      @participant = participant
    end

    def call
      Pod.transaction do
        @pod.lock!
        check!
        @pod.update!(confirmations: @pod.confirmations.merge(@participant.id => Time.current.iso8601))
        apply! if enough?
        @pod
      end
    end

    def settle
      Pod.transaction do
        @pod.lock!
        next if @pod.pending_result.nil? || @pod.disputed? || @pod.finished? || disqualified_winner?

        apply! if enough?
      end
    rescue NotAllowed
      nil # the staff enter this one; the player leaves all the same
    end

    private

    # A staff result entered while the report was pending wins: the stale pending is never applied.
    def check! # rubocop:disable Metrics/AbcSize -- one line per guard
      refuse("self_report_disabled") unless @pod.event.self_report_enabled
      refuse("not_seated") unless @pod.seated?(@participant)
      refuse("already_finished") if @pod.finished?
      refuse("disputed") if @pod.disputed?
      refuse("nothing_pending") if @pod.pending_result.nil?
      refuse("already_confirmed") if @pod.confirmations.key?(@participant.id)
    end

    def refuse(key)
      raise NotAllowed, key
    end

    def enough?
      needed = { "none" => 1, "one" => 2 }[@pod.result_confirmation]
      return @pod.confirmations.size >= needed if needed

      # Who left cannot confirm any more. One player's word is never enough, also when the others all left.
      playing = @pod.event_participants.reject(&:dropped?)
      @pod.confirmations.size >= 2 && (playing.map(&:id) - @pod.confirmations.keys).empty?
    end

    def disqualified_winner?
      @participant.drop_reason == "disqualified" && @pod.pending_result["winner_id"] == @participant.id
    end

    def apply!
      pending = @pod.pending_result
      if pending["type"] == "Win"
        winner = @pod.event_participants.find_by(id: pending["winner_id"])
        refuse("invalid_winner") if winner.nil?
        refuse("winner_penalised") if @pod.penalised?(winner)
      end
      Apply.call(pod: @pod, type: pending["type"], winner: winner, by: nil, games: pending["games"])
      @pod.update!(pending_result: nil, review_requested_at: nil)
    end
  end
end
