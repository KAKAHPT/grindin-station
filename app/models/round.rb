# frozen_string_literal: true

# Model representing a round in the tournament
class Round < ApplicationRecord
  # Locks a row for a step taken one at a time. Results and audit lines, which only point at the row, do not wait for it
  # as they would with Rails' own lock: a correction made meanwhile and this step could then block each other.
  STEP_LOCK = "FOR NO KEY UPDATE"

  belongs_to :event, counter_cache: true
  has_many :event_participants, -> { enrolled.not_eliminated }, through: :event
  has_many :pods, dependent: :destroy
  has_many :seatings, through: :pods
  has_many :results, -> { current }, dependent: nil, inverse_of: :round
  # Removed in one statement: one by one, the row a replaced result points at can go first, which makes that result
  # current again next to the one that is (Results::Apply#supersede), and the unique index refuses it.
  has_many :all_results, class_name: "Result", dependent: :delete_all, inverse_of: :round

  scope :published, -> { where(published: true) }
  scope :finished, -> { where.not(finished_at: nil) }
  scope :swiss_rounds, -> { where(type: "SwissRound") }
  scope :play_rounds, -> { where(is_play_round: true) }

  after_create :create_pods
  after_update :round_finished
  # The players' tables first, then the notices.
  after_update_commit :broadcast_live, if: -> { saved_changes.keys.intersect?(%w[published started_at finished_at]) }
  after_update_commit :notify_players, if: -> { saved_change_to_published?(to: true) }

  def finished?
    pods.all?(&:finished?)
  end

  def started?
    started_at.present?
  end

  def past?
    finished_at.present?
  end

  # Pods holding the round open: no result yet, a disputed result, or a judge call still open.
  def blocking_pods
    pods.preload(:judge_calls, :seatings, round: :results).sort_by(&:number)
      .reject { |pod| pod.report_status == :completed && !pod.open_judge_call? }
  end

  def closable?
    blocking_pods.empty?
  end

  # Closes the round, which moves the event on. One at a time: with two staff pressing at once the second waits for the
  # event's row, finds the round closed and gets false. So does whoever closes it while a penalty is taken back
  # (Infraction holds the round), when that left a seat without a result.
  def close!
    in_turn do
      next false if reload(lock: STEP_LOCK).past? || !settled?

      update!(finished_at: Time.current)
    end
  end

  # A cut table whose winner was taken away (SingleEliminationRound).
  def winnerless?(_pod) = false

  # Every table has its result and nobody disputes one.
  def settled? = blocking_pods.all? { |pod| pod.finished? && !pod.disputed? }

  # Takes the latest round back and opens the one before it again; with round 1 the start itself is taken back
  # (Tournaments::TakeBackStart). In turn with close!: false when the round is not the latest any more (undone already,
  # or closed and followed by another), nor once the event ended with it (Reopen first) or was canceled meanwhile.
  def undo! # rubocop:disable Metrics/AbcSize
    in_turn do
      next false if event.finished? || event.canceled?
      next false unless event.rounds.exists?(id: id, number: event.rounds.maximum(:number))

      remove_with_tables
      previous = event.rounds.reload.max_by(&:number)
      previous ? open_again(previous) : Tournaments::TakeBackStart.call(event, self)
      # The staff pages open on this round go to the one there is.
      ActiveRecord.after_all_transactions_commit { LiveBroadcasts.refresh_round(id) }
      true
    end
  end

  # The round goes, with its tables and results, and nothing else changes: what undo! starts with, and for whoever
  # settles the rest of the event itself (Events::Control, NoInternet::KeepAsPlayed). The caller holds the event.
  def remove_with_tables
    ActiveRecord::Associations::Preloader.new(records: [self], associations: { pods: :seatings }).call
    JudgeCall.table_gone(pods.map(&:id), event)
    destroy!
  end

  def advance_tournament!
    # No-op default. Override in subclasses (SwissRound, SingleEliminationRound).
  end

  def publish!
    update!(published: true)
  end
  alias published! publish!

  def byes
    results
      .where(type: "Advance")
      .where.not(event_participant_id: seatings.select(:event_participant_id))
  end

  # Byes, best ranked first; their participants come from one standings load.
  def ranked_byes
    byes = self.byes.to_a
    return byes if byes.empty?

    ranked = EventParticipant.standings_for(event).index_by(&:id)
    byes.each { |result| result.association(:event_participant).target = ranked.fetch(result.event_participant_id) }
    byes.sort_by { |result| -result.event_participant.rank_score }
  end

  private

  # Holds the event's row, read again. Raises NoInternet::Held when a computer runs the event without internet.
  def in_turn
    event.with_lock(STEP_LOCK) do
      NoInternet.refuse_held!(event)
      yield
    end
  end

  # The round before this one, which was undone.
  def open_again(previous)
    previous.update!(finished_at: nil)
    ::Standings::Snapshot.discard(event, previous.number)
    return unless event.single_elimination? && event.rounds.none?(SingleEliminationRound)

    # The one step back the state machine allows: undoing the first cut round. No state side effects apply.
    event.update_columns(state: Tournament.states[:swiss], updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # Publishing, starting or closing reloads the staff round pages. Publishing, starting the clock (the report
  # buttons and the clock appear on the players' tables) or reopening after the next round was undone also pushes
  # every table.
  def broadcast_live
    tables = saved_change_to_published?(to: true) || saved_change_to_started_at?(from: nil) ||
             saved_change_to_finished_at?(to: nil)
    Live::BroadcastRoundJob.perform_later(self, tables: tables, request_id: Turbo.current_request_id)
  end

  # The pairings are out: each player with an account gets a notification that leads to their table.
  def notify_players = Notify.round(self, kind: "round_published")

  def round_finished
    return unless finished_at.present? && finished_at_previously_changed?

    ::Standings::Snapshot.call(event, self) if is_a?(SwissRound) && event.is_a?(Tournament)
    advance_tournament!
  end
end
