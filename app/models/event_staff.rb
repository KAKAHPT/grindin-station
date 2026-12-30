# frozen_string_literal: true

# A user working one event in a role. The event's owner is its organizer without a row.
# organizer and judge: everything on the event (Settings and Staff stay with the owner/organizer);
# scorekeeper: rounds (publish, start, close), results, check-in and payment, no adding or dropping players;
# caster (stream commentator): read-only on the overview, the roster and the rounds.
class EventStaff < ApplicationRecord
  self.table_name = "event_staff"

  ROLES = %w[organizer judge scorekeeper caster].freeze

  belongs_to :event
  belongs_to :user

  validates :role, inclusion: { in: ROLES }
  validates :user_id, uniqueness: { scope: :event_id, message: :on_the_staff }
  # A judge never plays the event they judge (2026-12-09): checked when the row is made, becomes a judge or
  # gets the head judge mark, never on every save, so an old overlap never blocks a running event. Dropped and
  # waiting-list entries count as playing.
  validate :not_playing_this_event, if: :judge_check_needed?
  validate :head_judge_is_a_judge

  scope :judges, -> { where(role: "judge") }

  # Any entry counts: dropped and on the waiting list too.
  def self.plays?(event, user)
    EventParticipant.joins(:player).exists?(event_id: event&.id, players: { user_id: user&.id })
  end

  # The owner marks one judge of the event as head judge (judge profile, 2026-12-09); marking one clears the mark on
  # the event's other rows. false (with errors) when this row is not a judge or the judge plays the event.
  def mark_head_judge!(on)
    self.head_judge = on
    return false unless valid?

    transaction do
      event.event_staff.where.not(id: id).where(head_judge: true).update_all(head_judge: false) if on # rubocop:disable Rails/SkipsModelValidations
      save!
    end
    true
  rescue ActiveRecord::RecordNotUnique # another owner marked a head judge at the same moment
    errors.add(:head_judge, :taken)
    false
  end

  private

  def head_judge_is_a_judge
    errors.add(:head_judge, :judges_only) if head_judge && role != "judge"
  end

  def judge_check_needed?
    role == "judge" && (new_record? || will_save_change_to_role? || (will_save_change_to_head_judge? && head_judge))
  end

  def not_playing_this_event
    errors.add(:base, :plays_in_event) if self.class.plays?(event, user)
  end
end
