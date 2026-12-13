# frozen_string_literal: true

class Infraction < ApplicationRecord
  belongs_to :player
  belongs_to :event, optional: true
  belongs_to :pod, optional: true
  # The judge who gave it (judge profile, 2026-12-09); nil on older rows.
  belongs_to :given_by, class_name: "User", foreign_key: :given_by_user_id, optional: true, inverse_of: false

  enum :kind, {
    game_play_errors: 200,
    tournament_errors: 300,
    unsporting_conduct: 400
  }, default: :game_play_errors

  enum :category, {
    missed_trigger: 201,
    looking_at_extra_cards: 202,
    hidden_card_error: 203,
    mulligan_procedure_error: 204,
    game_rule_violation: 205,
    failure_to_maintain_game_state: 206,

    tardiness: 301,
    outside_assistance: 302,
    slow_play: 303,
    decklist_problem: 304,
    deck_problem: 305,
    limited_procedure_violation: 306,
    communication_policy_violation: 307,
    marked_cards: 308,
    insufficient_shuffling: 309,

    minor: 401,
    major: 402,
    improperly_determining_a_winner: 403,
    bribery_and_wagering: 404,
    aggressive_behaviour: 405,
    theft_of_tournament_material: 406,
    stalling: 407,
    cheating: 408
  }, default: :game_rule_violation

  enum :penalty, {
    warning: 0,
    game_loss: 1,
    match_loss: 2,
    disqualification: 3,
    priority_skip: 4
  }, default: :warning

  validate :must_match_kind_with_category
  validate :must_have_event_or_pod
  validates :description, presence: true

  after_create :create_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }
  after_destroy :remove_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }

  # A game loss, match loss or disqualification shows as a red bar on the player's row (owner, 2026-12-13): the open
  # pairings, My table, round pages and Judge Centers redraw when one is given or removed.
  after_commit :broadcast_penalty_bar, on: %i[create destroy], if: -> { pod_id.present? && penalty.in?(PodPenaltyHelper::SHOWN) }

  def must_have_event_or_pod
    errors.add(:base, "Must have event or pod") unless event.present? || pod.present?
  end

  def must_match_kind_with_category
    errors.add(:category, "must match penalty type") unless category_for_database / 100 * 100 == kind_for_database
  end

  def create_associated_penalty
    return if pod.blank? || event.blank?

    Events::SubmitResultJob.perform_now(
      type: "Penalty",
      event_participant: EventParticipant.find_by(event: event, player: player), round: pod.round, pod: pod
    )
  end

  def broadcast_penalty_bar
    Live::BroadcastPodJob.perform_later(pod_id: pod_id)
    LiveBroadcasts.refresh_judge_center(pod.round.event_id)
  end

  def remove_associated_penalty
    return if pod.blank? || event.blank?

    Penalty.current.destroy_by(round: pod.round,
                               event_participant: EventParticipant.find_by(
                                 event: event, player: player
                               ))
    ::Standings::Snapshot.refresh(pod.round)
  end
end
