# frozen_string_literal: true

module Live
  # Pushes a pod's state to the round page (and the tables still to finish, beside its Close round) and, while its
  # round is the current one, every seated participant's table. The pod comes by id, or (for a result, which belongs
  # to a participant and a round, not a pod) by the round and the seated participant. refresh: also morph-refresh the
  # round page, for changes that move the pod card's staff buttons. pairings: false skips the public pairings
  # page, for changes it does not show (judge calls).
  class BroadcastPodJob < ApplicationJob
    PRELOAD = [:event, :judge_calls, { round: :results },
               { seatings: { event_participant: [:event, WhoHelper::WHO] } },
               { event_participants: WhoHelper::WHO }].freeze

    def perform(pod_id: nil, round_id: nil, event_participant_id: nil, refresh: false, pairings: true, request_id: nil) # rubocop:disable Metrics/ParameterLists
      pod = find_pod(pod_id, round_id, event_participant_id)
      return unless pod&.round&.published?

      StreamKit.event_changed(pod.round.event_id)
      Time.use_zone(pod.event.local_zone) { broadcast(pod, refresh, pairings, request_id) }
    end

    private

    # In the event's own hours, as its pages.
    def broadcast(pod, refresh, pairings, request_id)
      broadcast_state(pod)
      broadcast_close(pod.round)
      refresh_public_pages(pod) if pairings
      LiveBroadcasts.refresh_round(pod.round_id, request_id: request_id) if refresh
      broadcast_tables(pod) if current_round?(pod.round)
    end

    # Pairings and a tournament's Judge Center (its tables without a result; a league's follows the league's own stream)
    # follow every pod change; standings only move when a round closes, so a pod change moves them only when it corrects
    # a closed round.
    def refresh_public_pages(pod)
      RefreshPublicJob.schedule!(pod.round.event_id, "pairings")
      RefreshPublicJob.schedule!(pod.round.event_id, "judges") if pod.event.is_a?(Tournament)
      RefreshPublicJob.schedule!(pod.round.event_id, "standings") if pod.round.past?
    end

    def find_pod(pod_id, round_id, event_participant_id)
      pods = Pod.preload(*PRELOAD)
      return pods.find_by(id: pod_id) if pod_id

      pods.joins(:seatings).find_by(round_id: round_id, seatings: { event_participant_id: event_participant_id })
    end

    def broadcast_state(pod)
      LiveBroadcasts.each_locale do |locale|
        Turbo::StreamsChannel.broadcast_replace_to(
          LiveBroadcasts.round_stream(pod.round_id, locale),
          target: "pod_#{pod.id}_state", partial: "organizer/pods/state", locals: { pod: pod }
        )
      end
    end

    # Only a tournament's round in play has a Close round.
    def broadcast_close(round)
      return unless round.event.is_a?(Tournament) && round.started? && !round.past?

      tables = round.blocking_pods.map(&:number)
      LiveBroadcasts.each_locale do |locale|
        Turbo::StreamsChannel.broadcast_replace_to(
          LiveBroadcasts.round_stream(round.id, locale),
          target: "round_#{round.id}_close", partial: "organizer/rounds/close", locals: { round: round, tables: tables }
        )
      end
    end

    def broadcast_tables(pod)
      pod.seatings.each do |seating|
        LiveBroadcasts.broadcast_table(Play::TableState.new(participant: seating.event_participant,
                                                            round: pod.round, pod: pod))
      end
    end

    # "My table" shows the latest published round only: a correction to an older one changes nothing there.
    def current_round?(round)
      round.event.rounds.published.maximum(:number) == round.number
    end
  end
end
