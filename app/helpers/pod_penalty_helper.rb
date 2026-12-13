# frozen_string_literal: true

# The red bar on a player's row of a table when a judge gave them a game loss, a match loss or a disqualification at
# that table (owner, 2026-12-13): public pairings, My table, the Judge Center and the organizer's round page. A
# warning shows nothing. Read once per event and render (also inside live broadcasts): a page of many tables or
# rounds (the bracket) makes one query.
module PodPenaltyHelper
  # Least to most severe: a player with two at the same table shows the worse.
  SHOWN = %w[game_loss match_loss disqualification].freeze

  # The penalty to show on this participant's row of this pod, or nil.
  def pod_penalty(pod, participant)
    pod_penalties_of(pod.round.event_id)[[pod.id, participant.player_id]]
  end

  # The red word after the player's name.
  def pod_penalty_word(penalty)
    return if penalty.nil?

    tag.span(t("pod_penalty.#{penalty}"), class: "pen-word", data: { penalty_word: true })
  end

  private

  # { [pod id, player id] => penalty } for the event's tables.
  def pod_penalties_of(event_id)
    @pod_penalties ||= {}
    @pod_penalties[event_id] ||= read_pod_penalties(event_id) # rubocop:disable Rails/HelperInstanceVariable
  end

  def read_pod_penalties(event_id)
    scope = Infraction.joins(pod: :round).where(rounds: { event_id: event_id }, penalty: SHOWN)
    rows = scope.pluck(:pod_id, :player_id, :penalty)
    rows.each_with_object({}) { |(pod_id, player_id, penalty), marks| mark(marks, [pod_id, player_id], penalty) }
  end

  def mark(marks, key, penalty)
    marks[key] = [marks[key], penalty].compact.max_by { |name| SHOWN.index(name) }
  end
end
