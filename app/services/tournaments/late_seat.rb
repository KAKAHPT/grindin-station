# frozen_string_literal: true

module Tournaments
  # Somebody was missing and round 1 is out already: while it is played they may take the free seat of a table of three
  # and play it. Nobody else moves, and the pairing has no part in it: the staff choose the table, which plays with four
  # from then on. They sit last, as whoever arrives late.
  module LateSeat
    # Why nobody was seated: the table reported meanwhile or is full, or the player is not in or sits somewhere.
    class Refused < StandardError; end

    extend self

    # The tables of three of round 1 with nothing reported yet, in their order. None in a 1v1 or from round 2 on.
    def tables(event)
      round = round_one(event)
      return [] unless round

      round.pods.order(:number).preload(:seatings, round: :results).select { |pod| free?(pod) }
    end

    # Of the event's players, who already has a table or a bye in round 1.
    def placed_ids(event)
      round = round_one(event)
      return Set.new unless round

      (round.seatings.pluck(:event_participant_id) + round.byes.pluck(:event_participant_id)).to_set
    end

    def call(participant:, pod_id:, by:)
      event = participant.event
      event.with_lock(Round::STEP_LOCK) do
        NoInternet.refuse_held!(event)
        pod = Pod.lock.find_by(id: pod_id, round: round_one(event)) # in turn with a report sent at this moment
        raise Refused unless pod && free?(pod) && waits?(participant.reload, event)

        sit(participant, pod)
        Audit.record(:late_player_seated, actor: by, subject: participant, event: event,
                                          participant_id: participant.id, table: pod.number)
        pod
      end
    end

    private

    # The player hears their table, and the three see them there.
    def sit(participant, pod)
      pod.update!(size: Event::PREFERRED_POD_SIZE)
      pod.seatings.create!(event_participant: participant, order: pod.seatings.map(&:order).max + 1,
                           assigned_by: "manual")
      check_in(participant)
      Notify.create_for([participant.player.user_id], kind: "round_published", subject: pod.round)
      Live::BroadcastRoundJob.perform_later(pod.round, tables: true)
    end

    # They are here: where check-in is used, a start made again after an undo does not leave them out.
    def check_in(participant)
      participant.update!(checked_in: true) if participant.event.event_participants.enrolled.exists?(checked_in: true)
    end

    def round_one(event)
      return unless event.multiplayer? && event.state == "swiss" && event.rounds.to_a.one?

      event.rounds.find { |round| round.number == 1 && round.published? && !round.past? }
    end

    def free?(pod)
      pod.seatings.size == Event::SMALLER_POD_SIZE && pod.pending_result.nil? && !pod.disputed? &&
        pod.current_results.empty?
    end

    def waits?(participant, event) = participant.enrolled? && placed_ids(event).exclude?(participant.id)
  end
end
