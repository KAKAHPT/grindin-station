# frozen_string_literal: true

module DeckChecks
  # A judge records a deck check (Judge Center, 2026-12-12): all good, or a problem with what was wrong. started_at
  # comes from the browser (when the check dialog opened): kept only when it is within the last day. Every open
  # Judge Center of the event is refreshed.
  class Record
    def self.call(event:, judge:, participant:, pod:, outcome:, body:, started_at:) # rubocop:disable Metrics/ParameterLists -- keywords, one per column
      check = event.deck_checks.create!(user: judge, event_participant: participant, pod: pod, outcome: outcome,
                                        body: body, started_at: plausible(started_at),
                                        round_number: pod&.round&.number, table_number: pod&.number)
      Audit.record("deck_check_recorded", actor: judge, subject: check, event: event, outcome: check.outcome,
                                          participant_id: participant.id)
      LiveBroadcasts.refresh_judge_center(event.id)
      check
    end

    def self.plausible(time)
      time if time&.between?(1.day.ago, Time.current)
    end
  end
end
