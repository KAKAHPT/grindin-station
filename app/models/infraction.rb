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

  # What a player got in the other events (events.show_penalty_history), latest first. One taken off the site
  # counts nowhere, and a removed account's are gathered for nobody.
  scope :elsewhere, lambda { |event, player|
    next none if player.user&.anonymized?

    where(player: player, event_id: Event.shown.visible_of_both.where.not(id: event.id).select(:id))
      .includes(:event).order(created_at: :desc, id: :desc)
  }

  before_validation :sit_at_the_table, on: :create, if: -> { pod.nil? && costs_the_match? }
  validate :must_match_kind_with_category
  validate :must_have_event_or_pod
  validates :description, presence: true
  # Given from the roster to who is at no table it would count nowhere. (A disqualification takes the player out.)
  validate :must_have_a_table_to_lose, on: :create, if: -> { pod.nil? && event.present? && penalty == "match_loss" }

  # Before the row is written: it holds its table from then on, and whoever enters a result has the event first.
  before_create :hold_the_event, if: -> { pod && costs_the_match? }
  before_create :refuse_a_second_one, if: -> { pod && costs_the_match? }
  # A disqualification takes the player out of the tournament (2026-12-25); taken back, they return.
  after_create :take_out_of_the_event, if: :disqualifies?
  after_create :create_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }
  after_create :rank_again, if: :disqualifies?
  before_destroy :hold_the_event, prepend: true, if: -> { pod && costs_the_match? }
  after_destroy :bring_back, if: :disqualifies?
  after_destroy :remove_associated_penalty, if: lambda {
    Infraction.penalties.slice(:match_loss, :disqualification).value?(penalty_for_database)
  }

  after_destroy :rank_again, if: :disqualifies?

  # A game loss, match loss or disqualification shows as a red row (2026-12-13): the open pairings, My table,
  # round pages and Judge Centers redraw when one is given or removed.
  after_commit :broadcast_penalty_bar, on: %i[create destroy], if: -> { pod_id.present? && penalty.in?(PodPenaltyHelper::SHOWN) }

  # Out of the tournament; in a league it counts for that game.
  def disqualifies? = penalty == "disqualification" && event.is_a?(Tournament)

  def costs_the_match? = penalty.in?(%w[match_loss disqualification])

  def must_have_a_table_to_lose
    errors.add(:base, :no_table_for_penalty)
  end

  def must_have_event_or_pod
    errors.add(:base, :no_event) unless event.present? || pod.present?
  end

  def must_match_kind_with_category
    errors.add(:category, :wrong_kind) unless category_for_database / 100 * 100 == kind_for_database
  end

  def create_associated_penalty
    return if pod.blank? || event.blank?

    Events::SubmitResultJob.perform_now(type: "Penalty", event_participant: entry, round: pod.round, pod: pod)
    drop_the_win_waiting
  end

  def broadcast_penalty_bar
    Live::BroadcastPodJob.perform_later(pod_id: pod_id)
    LiveBroadcasts.refresh_judge_center(event_id || pod.round.event_id)
  end

  # The seat takes what the table says; at a table with no result yet it is free again.
  def remove_associated_penalty
    return if pod.blank? || event.blank?

    hold_the_table
    return if another_penalty_stands?

    penalty = Penalty.current.find_by(round: pod.round,
                                      event_participant: EventParticipant.find_by(event: event, player: player))
    lift(penalty) if penalty
  end

  private

  # Given from the roster to a player at a table being played: it is that table's too, which then needs another winner.
  def sit_at_the_table
    hold_the_event # in turn with whoever is being seated at this moment (Tournaments::LateSeat)
    self.pod = Pod.joins(:round, seatings: :event_participant)
      .find_by(rounds: { event_id: event_id, published: true, finished_at: nil },
               event_participants: { player_id: player_id })
  end

  # Two judges giving the same one: taking one back would leave the other standing, unseen. The table is held, so the
  # second finds the first.
  def refuse_a_second_one
    Pod.lock.where(id: pod_id).pick(:id)
    return unless Infraction.exists?(event: event, player: player, pod: pod, penalty: penalty)

    errors.add(:base, :already_penalised)
    throw :abort
  end

  # A win they reported and nobody confirmed yet: the table says again who won.
  def drop_the_win_waiting
    pod.reload
    pod.clear_report_state! if !pod.disputed? && pod.pending_result&.dig("winner_id") == entry.id
  end

  def entry = event.event_participants.find_by(player_id: player_id)

  def take_out_of_the_event
    entry&.then { |participant| Registrations::Drop.call(participant: participant, by: given_by, reason: "disqualified") }
  end

  # A player who had dropped before stays out, with the place that gives. With another disqualification here nothing
  # changes, but it is that one which keeps them out from now on.
  def bring_back
    participant = entry
    return unless participant&.drop_reason == "disqualified"

    left_before = participant.dropped_at&.before?(created_at)
    other = Infraction.where(event: event, player: player, penalty: "disqualification").minimum(:created_at)
    return (participant.update!(dropped_at: other) unless left_before) if other
    return participant.update!(drop_reason: "drop") if left_before

    Registrations::UndoDrop.call(participant: participant)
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
    seat = { pod: pod, participant: penalty.event_participant }
    return Results::LiftPenalty.call(**seat) if closed_since?(penalty) || Results::LiftPenalty.told?(**seat)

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
