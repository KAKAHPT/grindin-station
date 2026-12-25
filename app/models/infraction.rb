# frozen_string_literal: true

class Infraction < ApplicationRecord # rubocop:disable Metrics/ClassLength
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

  before_validation :sit_at_the_cut_table, on: :create, if: -> { pod.nil? && disqualifies? }
  validate :must_match_kind_with_category
  validate :must_have_event_or_pod
  validates :description, presence: true

  # Before the row is written: it holds its table from then on, and whoever enters a result has the event first.
  before_create :hold_the_event, if: -> { pod && penalty.in?(%w[match_loss disqualification]) }
  # A disqualification takes the player out of the tournament (owner, 2026-12-25); taken back, they return.
  after_create :take_out_of_the_event, if: :disqualifies?
  after_create :create_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }
  after_create :rank_again, if: :disqualifies?
  before_destroy :hold_the_event, prepend: true, if: -> { pod && penalty.in?(%w[match_loss disqualification]) }
  after_destroy :bring_back, if: :disqualifies?
  after_destroy :remove_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }

  after_destroy :rank_again, if: :disqualifies?

  # A game loss, match loss or disqualification shows as a red row (owner, 2026-12-13): the open pairings, My table,
  # round pages and Judge Centers redraw when one is given or removed.
  after_commit :broadcast_penalty_bar, on: %i[create destroy], if: -> { pod_id.present? && penalty.in?(PodPenaltyHelper::SHOWN) }

  # Out of the tournament; in a league it counts for that game.
  def disqualifies? = penalty == "disqualification" && event.is_a?(Tournament)

  def must_have_event_or_pod
    errors.add(:base, :no_event) unless event.present? || pod.present?
  end

  def must_match_kind_with_category
    errors.add(:category, :wrong_kind) unless category_for_database / 100 * 100 == kind_for_database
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
    LiveBroadcasts.refresh_judge_center(event_id || pod.round.event_id)
  end

  # The seat is free again while the round is open; once the round has closed it takes what the table says.
  def remove_associated_penalty
    return if pod.blank? || event.blank?

    hold_the_table
    return if another_penalty_stands?

    penalty = Penalty.current.find_by(round: pod.round,
                                      event_participant: EventParticipant.find_by(event: event, player: player))
    lift(penalty) if penalty
  end

  private

  # Given from the roster to a player at a table of the cut being played: it is that table's too, which then needs
  # another winner.
  def sit_at_the_cut_table
    self.pod = Pod.joins(:round, seatings: :event_participant)
      .find_by(rounds: { event_id: event_id, type: "SingleEliminationRound", published: true, finished_at: nil },
               event_participants: { player_id: player_id })
  end

  def entry = event.event_participants.find_by(player_id: player_id)

  def take_out_of_the_event
    entry&.then { |participant| Registrations::Drop.call(participant: participant, by: given_by, reason: "disqualified") }
  end

  # Not a player who had dropped before, nor one with another disqualification here.
  def bring_back
    return if Infraction.exists?(event: event, player: player, penalty: "disqualification")

    entry&.then { |participant| Registrations::UndoDrop.call(participant: participant) if participant.drop_reason == "disqualified" }
  end

  def rank_again = (Tournaments::FinishTournamentJob.perform_now(event) if event.finished?)

  # A tournament before its tables, as every step does (Round#close!): a result changed in a closed round draws the
  # round waiting after it again (Results::Apply#redraw_waiting_round), and nobody may be holding that one's tables. A
  # league draws nothing again, and there a table comes before the league (Leagues::SettlePod).
  def hold_the_event
    Event.lock(Round::STEP_LOCK).where(id: event_id).pick(:id) if event.is_a?(Tournament)
  end

  # The table: of two removed at once the second one sees the first gone. The round: not while it is being closed, which
  # would leave the seat without a result.
  def hold_the_table
    hold_the_event
    pod.lock!
    pod.round.lock!(Round::STEP_LOCK)
  end

  def lift(penalty)
    return Results::LiftPenalty.call(pod: pod, participant: penalty.event_participant) if closed_since?(penalty)

    penalty.destroy!
    ::Standings::Snapshot.refresh(pod.round)
  end

  def another_penalty_stands?
    Infraction.exists?(event: event, player: player, pod: pod, penalty: %i[match_loss disqualification])
  end

  # Closed now, or closed when the penalty was written and open again since (it stands on the row it replaced).
  def closed_since?(penalty)
    return false unless pod.seated?(penalty.event_participant)

    pod.round.past? || Result.exists?(superseded_by_id: penalty.id)
  end
end
