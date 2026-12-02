# frozen_string_literal: true

# A call for a judge, from a table (pod) or a player, worked from the Judge Center.
class JudgeCall < ApplicationRecord
  # open: waiting for a judge; acknowledged: a judge is on it; closed: dealt with; unanswered: nobody took it
  # within ANSWER_WINDOW, so it left the queue (kept in the history for the head judge).
  STATUSES = %w[open acknowledged closed unanswered].freeze
  ANSWER_WINDOW = 5.minutes
  REASON_MAX_LENGTH = 500

  belongs_to :event
  belongs_to :pod, optional: true
  belongs_to :participant, class_name: "EventParticipant", foreign_key: :event_participant_id,
                           optional: true, inverse_of: false
  belongs_to :acknowledged_by, class_name: "User", foreign_key: :acknowledged_by_user_id,
                               optional: true, inverse_of: false

  scope :open_or_acknowledged, -> { where(status: %w[open acknowledged]) }
  scope :closed, -> { where(status: "closed") }
  scope :over, -> { where(status: %w[closed unanswered]) }
  scope :stale, -> { where(status: "open", created_at: ..ANSWER_WINDOW.ago) }

  validates :reason, presence: true, length: { maximum: REASON_MAX_LENGTH }
  validates :status, inclusion: { in: STATUSES }
  validate :stays_closed, if: -> { status_in_database.in?(%w[closed unanswered]) && has_changes_to_save? }
  validate :acknowledged_from_open, if: -> { acknowledged? && will_save_change_to_acknowledged_at? }

  after_create_commit { JudgeCalls::ExpireJob.schedule(id) }

  # A call shows on the table (and the pod card when it has a pod) and in every open Judge Center.
  after_commit on: %i[create update] do
    LiveBroadcasts.refresh_judge_center(event_id)
    if pod_id then Live::BroadcastPodJob.perform_later(pod_id: pod_id, pairings: false)
    elsif event_participant_id then Live::BroadcastTableJob.perform_later(event_participant_id)
    end
  end

  STATUSES.each { |status| define_method(:"#{status}?") { self.status == status } }

  def acknowledge!(by:)
    update!(status: "acknowledged", acknowledged_by: by, acknowledged_at: Time.current)
  end

  # The head judge sends a judge to the call, or moves it to another one.
  def assign!(to:)
    update!(status: "acknowledged", acknowledged_by: to, acknowledged_at: acknowledged_at || Time.current)
  end

  # Nobody took the call in time: it leaves the queue. A call a judge is on, or one already over, stays as it is.
  def expire!
    return unless open? && created_at <= ANSWER_WINDOW.ago

    update!(status: "unanswered", closed_at: Time.current)
  end

  # Allowed from open too; whoever closes an unacknowledged call is recorded as handling it.
  def close!(by:)
    update!(status: "closed", closed_at: Time.current,
            acknowledged_by: acknowledged_by || by, acknowledged_at: acknowledged_at || Time.current)
  end

  private

  # Only an open call can be acknowledged (not a second time).
  def acknowledged_from_open
    errors.add(:status, :invalid) unless status_in_database == "open"
  end

  # A closed call is final: no reopening, no second close.
  def stays_closed
    errors.add(:status, :invalid)
  end
end
