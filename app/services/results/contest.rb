# frozen_string_literal: true

module Results
  # A seated player contests the pod's pending or applied result: the pod is disputed until
  # staff reports it, a judge is called (the staff's notice says the table was contested) and the table is told.
  class Contest
    def self.call(pod:, participant:, reason:)
      new(pod: pod, participant: participant, reason: reason).call
    end

    def initialize(pod:, participant:, reason:)
      @pod = pod
      @participant = participant
      @reason = reason
    end

    def call # rubocop:disable Metrics/MethodLength
      Pod.transaction do
        Event.lock("FOR KEY SHARE").find(@pod.round.event_id) # the judge call needs it, and it comes before the tables
        @pod.lock!
        @pod.round.lock!("FOR SHARE") # not while somebody closes it
        check!
        @pod.update!(disputed: true)
        detail = { kind: "contested", text: @reason.truncate(JudgeCall::REASON_MAX_LENGTH) }
        judge_call = JudgeCalls::Open.call(event: @pod.event, pod: @pod, participant: @participant, detail: detail,
                                           kind: "table_contested")
        Notify.participants(@pod, kind: "result_contested", subject: judge_call)
        @pod
      end
    end

    private

    def check! # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity -- one line per guard
      refuse("self_report_disabled") unless @pod.event.self_report_enabled
      refuse("not_seated") unless @pod.seated?(@participant)
      refuse("round_closed") if @pod.round.finished_at.present? || @pod.event.finished?
      refuse("disputed") if @pod.disputed?
      refuse("nothing_to_contest") unless @pod.pending_result || @pod.finished?
      refuse("reason_required") if @reason.blank?
    end

    def refuse(key)
      raise NotAllowed, key
    end
  end
end
