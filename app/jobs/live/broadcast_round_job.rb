# frozen_string_literal: true

module Live
  # A round was published, started or closed: morph-refresh its staff pages and, on publishing or starting the
  # clock, push every participant their table (a pod, or a bye). Then My table and the Event page refresh whole, for the
  # banner's round and clock and the player's place, and the Judge Center, whose tables are the round's (left on the
  # round before, a penalty given there fell on an old table).
  class BroadcastRoundJob < ApplicationJob
    def perform(round, tables: false, request_id: nil)
      LiveBroadcasts.refresh_round(round.id, request_id: request_id)
      LiveBroadcasts.refresh_pairings(round.event_id, request_id: request_id)
      LiveBroadcasts.refresh_standings(round.event_id, request_id: request_id)
      push_tables(round) if tables && round.published?
      LiveBroadcasts.refresh_rounds(round.event_id, request_id: request_id)
      LiveBroadcasts.refresh_judge_center(round.event_id)
      StreamKit.event_changed(round.event_id)
    end

    private

    def push_tables(round)
      pod_of = pods_by_participant(round)
      round.event_participants.preload(:event).find_each do |participant|
        pod = pod_of[participant.id]
        LiveBroadcasts.broadcast_table(Play::TableState.new(participant: participant, round: round, pod: pod))
      end
    end

    def pods_by_participant(round)
      round.pods.preload(*BroadcastPodJob::PRELOAD).each_with_object({}) do |pod, map|
        pod.seatings.each { |seating| map[seating.event_participant_id] = pod }
      end
    end
  end
end
