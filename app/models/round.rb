# frozen_string_literal: true

# Model representing a round in the tournament
class Round < ApplicationRecord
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
