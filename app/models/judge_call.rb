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

  validates :reason, presence: true, unless: -> { details.any? }
  validates :reason, length: { maximum: REASON_MAX_LENGTH }
  validates :status, inclusion: { in: STATUSES }
  validate :stays_closed, if: -> { status_in_database.in?(%w[closed unanswered]) && has_changes_to_save? }
  validate :acknowledged_from_open, if: -> { acknowledged? && will_save_change_to_acknowledged_at? }

  after_create_commit { JudgeCalls::ExpireJob.schedule(id) }

  # A call shows on the table (and the pod card when it has a pod) and in every open Judge Center. A league table
  # lives on the league page, which refreshes as a whole.
  after_commit on: %i[create update] do
    LiveBroadcasts.refresh_judge_center(event_id)
    if event.is_a?(League) then Turbo::StreamsChannel.broadcast_refresh_later_to(event, :tables)
    elsif pod_id then Live::BroadcastPodJob.perform_later(pod_id: pod_id, pairings: false)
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

  # The stopwatch of the judge at the table: started on arriving, stopped when the matter is settled.
  def start_timer!
    raise ActiveRecord::RecordInvalid, self unless acknowledged? && timer_started_at.nil?

    update!(timer_started_at: Time.current)
  end

  def stop_timer!
    raise ActiveRecord::RecordInvalid, self unless timer_running?

    update!(timer_stopped_at: Time.current)
  end

  def timer_running? = timer_started_at.present? && timer_stopped_at.nil?
  def timer_stopped? = timer_stopped_at.present?

  # The time measured, in whole minutes, rounded up (a table's extra time is kept in minutes).
  def timer_minutes
    timer_stopped? ? ((timer_stopped_at - timer_started_at) / 60).ceil.clamp(1..) : 0
  end

  # Gives the table the time the judge took, as extra time; once per call.
  def give_time!
    raise ActiveRecord::RecordInvalid, self unless pod && timer_stopped? && time_given.nil?

    transaction do
      pod.update!(extra_time: pod.extra_time + timer_minutes)
      update!(time_given: timer_minutes)
    end
  end

  # Allowed from open too; whoever closes an unacknowledged call is recorded as handling it. A running stopwatch
  # stops; give_time hands its time to the table on the way out, minutes gives the table those minutes instead (the
  # caller checks their range).
  def close!(by:, give_time: false, minutes: nil)
    transaction do
      self.timer_stopped_at ||= Time.current if timer_started_at
      give_on_close!(give_time, minutes)
      update!(status: "closed", closed_at: Time.current,
              acknowledged_by: acknowledged_by || by, acknowledged_at: acknowledged_at || Time.current)
    end
  end

  # A stopwatch was used at a table and its time was not given yet: resolving offers that time first.
  def time_to_give? = pod.present? && timer_started_at.present? && time_given.nil? && status == "acknowledged"

  # Resolving a call at a table always asks whether the table gets extra time (owner, 2026-12-14; before, only after
  # the stopwatch).
  def asks_extra_time? = pod.present? && time_given.nil? && status == "acknowledged"

  private

  # The stopwatch's time or picked minutes, whichever the judge chose on resolving.
  def give_on_close!(give_time, minutes)
    if minutes
      give_minutes!(minutes)
    elsif give_time && time_to_give?
      give_time!
    end
  end

  # Minutes the judge picked on resolving, added to the table's extra time; once per call.
  def give_minutes!(minutes)
    raise ActiveRecord::RecordInvalid, self unless pod && time_given.nil? && minutes.positive?

    pod.update!(extra_time: pod.extra_time + minutes)
    self.time_given = minutes
  end

  # Only an open call can be acknowledged (not a second time).
  def acknowledged_from_open
    errors.add(:status, :invalid) unless status_in_database == "open"
  end

  # A closed call is final: no reopening, no second close.
  def stays_closed
    errors.add(:status, :invalid)
  end
end
