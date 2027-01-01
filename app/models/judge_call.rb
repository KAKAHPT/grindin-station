# frozen_string_literal: true

# A call for a judge, from a table (pod) or a player, worked from the Judge Center.
class JudgeCall < ApplicationRecord # rubocop:disable Metrics/ClassLength -- one call's steps, each taken in turn
  # open: waiting for a judge; acknowledged: a judge is on it; closed: dealt with; unanswered: nobody took it
  # within ANSWER_WINDOW, so it left the queue (kept in the history for the head judge).
  STATUSES = %w[open acknowledged closed unanswered].freeze
  ANSWER_WINDOW = 5.minutes
  REASON_MAX_LENGTH = 500
  RULING_MAX_LENGTH = 300
  # What became of the ruling of a call passed on (ask!).
  OUTCOMES = %w[kept changed].freeze

  belongs_to :event
  belongs_to :pod, optional: true
  belongs_to :participant, class_name: "EventParticipant", foreign_key: :event_participant_id,
                           optional: true, inverse_of: false
  belongs_to :acknowledged_by, class_name: "User", foreign_key: :acknowledged_by_user_id,
                               optional: true, inverse_of: false
  belongs_to :asked_by, class_name: "User", foreign_key: :asked_by_user_id, optional: true, inverse_of: false

  scope :open_or_acknowledged, -> { where(status: %w[open acknowledged]) }
  scope :closed, -> { where(status: "closed") }
  scope :over, -> { where(status: %w[closed unanswered]) }
  scope :stale, -> { where(status: "open", updated_at: ..ANSWER_WINDOW.ago) }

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

  # These tables are going, with their round: nobody goes to one that is not there (it stayed in the Judge Center with
  # no table). The tables are held first, all of them and also without a call, as in_turn and JudgeMarks do: a judge
  # changing from one of them to another would otherwise wait for this step while it waits for them.
  def self.table_gone(pod_ids, event)
    Pod.where(id: pod_ids).order(:id).lock.ids
    calls = open_or_acknowledged.where(pod_id: pod_ids)
    return if calls.none?

    calls.update_all(status: "closed", closed_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    ActiveRecord.after_all_transactions_commit { LiveBroadcasts.refresh_judge_center(event.id) }
  end

  # Since when it waits for an answer: a waiting call is only written when something is added to it (a contest, a second
  # reason), which has its own ANSWER_WINDOW.
  def waiting_since = updated_at

  def acknowledge!(by:)
    in_turn do
      update!(status: "acknowledged", acknowledged_by: by, acknowledged_at: Time.current)
      judge_comes
    end
  end

  # The head judge sends a judge to the call, or moves it to another one. A call passed on is moved only by who has it
  # now or an organizer, never back to the judge who asked.
  def assign!(to:, by: nil)
    in_turn do
      refuse_passed if asked? && live? && (to.id == asked_by_user_id || !decided_by?(by))
      update!(status: "acknowledged", acknowledged_by: to, acknowledged_at: acknowledged_at || Time.current)
      judge_comes
    end
  end

  # The judge at the call passes it to the head judge (to, or the event's organizer: of), with what they ruled; the
  # call's clock goes on. false when the same judge had passed it already (pressed twice).
  def ask!(to:, of:, by:, ruling:, appeal: false)
    in_turn do
      next false if live? && asked? && asked_by_user_id == by.id

      refuse_asking(to, by)
      update!(asked_by: by, asked_at: Time.current, ruling: ruling, appeal: appeal, acknowledged_by: to,
              details: details + [{ "kind" => "asked", "of" => of }])
      judge_comes
      true
    end
  end

  # The judge who passed the call on has it again, as before they asked: whoever they asked may not come. false when
  # they had taken it back already (pressed twice).
  def take_back!(by:)
    in_turn do
      next false if back_with?(by)
      raise JudgeCalls::Refused, :over unless live?

      refuse_passed unless asked_by_user_id == by.id
      update!(asked_by: nil, asked_at: nil, ruling: nil, appeal: false, acknowledged_by: by,
              details: details.reject { |detail| detail["kind"] == "asked" })
      judge_comes
      true
    end
  end

  def asked? = asked_at.present?

  # Whom it was passed to: "head_judge", or "organizer" when the event had no head judge.
  def asked_of = details.find { |detail| detail["kind"] == "asked" }&.dig("of")

  # Who says what becomes of the ruling: whoever the call is with now, and the event's organizers.
  def decided_by?(user)
    user.present? && (user.id == acknowledged_by_user_id || user.staff_role_for(event) == "organizer")
  end

  # Nobody took the call in time: it leaves the queue. A call a judge is on, or one already over, stays as it is.
  def expire!
    in_turn do
      next unless open? && waiting_since <= ANSWER_WINDOW.ago

      update!(status: "unanswered", closed_at: Time.current)
    end
  end

  # The stopwatch of the judge at the table: started on arriving, stopped when the matter is settled. Stopped by
  # mistake it goes on from what it had measured, until that time is given to the table.
  def start_timer!
    in_turn do
      raise ActiveRecord::RecordInvalid, self unless acknowledged? && !timer_running? && time_given.nil?

      measured = timer_stopped? ? timer_stopped_at - timer_started_at : 0
      update!(timer_started_at: Time.current - measured, timer_stopped_at: nil)
    end
  end

  def stop_timer!
    in_turn do
      raise ActiveRecord::RecordInvalid, self unless timer_running?

      update!(timer_stopped_at: Time.current)
    end
  end

  # to: what the pressed button said, "start" or "stop"; when another judge did it already nothing changes. A page from
  # before the buttons said it sends none: the first press starts, the second stops.
  def timer!(to)
    to = timer_started_at ? "stop" : "start" if to.blank?
    return (start_timer! unless timer_running?) if to == "start"

    stop_timer! unless timer_stopped?
  end

  def timer_running? = timer_started_at.present? && timer_stopped_at.nil?
  def timer_stopped? = timer_stopped_at.present?

  # The time measured, in whole minutes, rounded up (a table's extra time is kept in minutes).
  def timer_minutes
    timer_stopped? ? ((timer_stopped_at - timer_started_at) / 60).ceil.clamp(1..) : 0
  end

  # Gives the table the time the judge took, as extra time; once per call.
  def give_time!
    in_turn do
      raise ActiveRecord::RecordInvalid, self unless pod && timer_stopped? && time_given.nil?

      give_minutes!(timer_minutes)
      save!
    end
  end

  # Allowed from open too; whoever closes an unacknowledged call is recorded as handling it. A running stopwatch
  # stops; give_time hands its time to the table on the way out, minutes gives the table those minutes instead (the
  # caller checks their range). A call passed on closes only with its outcome, under the name of whoever decided.
  def close!(by:, give_time: false, minutes: nil, outcome: nil)
    in_turn do
      raise ActiveRecord::RecordInvalid, self unless live?

      if asked?
        refuse_passed unless outcome.in?(OUTCOMES) && decided_by?(by)
        assign_attributes(ruling_outcome: outcome, acknowledged_by: by)
      end
      stop_the_stopwatch
      give_on_close!(give_time, minutes)
      over!(by)
    end
  end

  # The table's result was entered, or the event moved on: the call ends with it, whatever was being decided.
  def settle!(by:)
    in_turn do
      raise ActiveRecord::RecordInvalid, self unless live?

      over!(by)
    end
  end

  # A stopwatch was used at a table and its time was not given yet: resolving offers that time first.
  def time_to_give? = pod.present? && timer_started_at.present? && time_given.nil? && status == "acknowledged"

  # Resolving a call at a table always asks whether the table gets extra time (before, only after
  # the stopwatch).
  def asks_extra_time? = pod.present? && time_given.nil? && status == "acknowledged"

  private

  # Two judges on one call: the second waits, and finds it as the first left it. The table first, as JudgeCalls::Open
  # and whoever enters its result; its extra time is read again with it.
  def in_turn
    transaction do
      Pod.lock.where(id: pod_id).pick(:id) if pod_id
      reload(lock: true)
      yield
    end
  end

  def live? = status.in?(%w[open acknowledged])

  def stop_the_stopwatch
    self.timer_stopped_at ||= Time.current if timer_started_at
  end

  def over!(by)
    stop_the_stopwatch
    update!(status: "closed", closed_at: Time.current,
            acknowledged_by: acknowledged_by || by, acknowledged_at: acknowledged_at || Time.current)
  end

  def refuse_asking(to, by)
    refuse_passed if live? && asked?
    raise JudgeCalls::Refused, (live? ? :waiting : :over) unless acknowledged?
    raise JudgeCalls::Refused, :yourself if to == by
    raise JudgeCalls::Refused.new(:taken, name: to.display_name) if to.id == acknowledged_by_user_id
  end

  def back_with?(judge) = acknowledged? && !asked? && acknowledged_by_user_id == judge.id

  def refuse_passed
    raise JudgeCalls::Refused.new(:passed, name: acknowledged_by&.display_name)
  end

  # Whoever answers the call is not watching another table any more.
  def judge_comes = JudgeMark.leave_for(pod_id, event_id: event_id, user_id: acknowledged_by_user_id)

  # The stopwatch's time or picked minutes, whichever the judge chose on resolving. A table that has this call's time
  # already keeps it (another judge gave it meanwhile), and the call closes.
  def give_on_close!(give_time, minutes)
    return if time_given

    if minutes
      give_minutes!(minutes)
    elsif give_time && time_to_give?
      give_minutes!(timer_minutes)
    end
  end

  # Minutes the judge picked on resolving, or the stopwatch's, added to the table's extra time; once per call.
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
