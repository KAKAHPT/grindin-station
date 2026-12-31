# frozen_string_literal: true

module DeckChecks
  # A judge records a deck check (Judge Center, 2026-12-12): all good, or a problem with what was wrong. started_at
  # comes from the browser (when the check dialog opened): kept only when it is within the last day. Every open
  # Judge Center of the event is refreshed.
  # time: { minutes:, known: } gives the table extra time with the check, known being what the form said earlier checks
  # had given. The table is held: when it finished meanwhile, or another check gave it time the form did not know of,
  # the check is saved alone and its no_time says why (:over, :had_time). Minutes out of range are refused.
  class Record
    def self.call(event:, judge:, participant:, pod:, outcome:, body:, started_at:, time: nil) # rubocop:disable Metrics/ParameterLists -- keywords, one per column
      check = event.deck_checks.new(user: judge, event_participant: participant, outcome: outcome, body: body,
                                    started_at: plausible(started_at),
                                    round_number: pod&.round&.number, table_number: pod&.number)
      new(check, pod, time).save!
      Audit.record("deck_check_recorded", actor: judge, subject: check, event: event, outcome: check.outcome,
                                          participant_id: participant.id, time_given: check.time_given)
      LiveBroadcasts.refresh_judge_tools(event.id)
      check
    end

    def self.plausible(time)
      time if time&.between?(1.day.ago, Time.current)
    end

    def initialize(check, pod, time)
      @check = check
      @pod = pod
      @time = time
    end

    def save!
      DeckCheck.transaction do
        # nil when the table went with its round meanwhile: the check is about the player.
        @check.pod = @pod && Pod.lock.find_by(id: @pod.id)
        @check.time_given = minutes if @time
        @check.save!
        ::Pods::ExtraTime.give(@check.pod, @check.time_given) if @check.time_given
      end
    end

    private

    # What goes to the table now; nil with the reason in no_time.
    def minutes
      @check.no_time = reason_for_none(TableTime.new(@check.pod))
      return if @check.no_time

      ::Pods::ExtraTime.minutes(@time[:minutes]) || refuse
    end

    def reason_for_none(table)
      return :over unless table.offered?

      :had_time if table.given != @time[:known]
    end

    def refuse
      @check.errors.add(:time_given, :invalid)
      raise ActiveRecord::RecordInvalid, @check
    end
  end
end
