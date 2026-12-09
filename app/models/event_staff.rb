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
  validates :user_id, uniqueness: { scope: :event_id }
  # A judge never plays the event they judge (owner, 2026-12-09): checked when the row is made, becomes a judge or
  # gets the head judge mark, never on every save, so an old overlap never blocks a running event. Dropped and
  # waiting-list entries count as playing.
  validate :not_playing_this_event, if: :judge_check_needed?

  scope :judges, -> { where(role: "judge") }

  private

  def judge_check_needed?
    role == "judge" && (new_record? || will_save_change_to_role? || (will_save_change_to_head_judge? && head_judge))
  end

  def not_playing_this_event
    plays = EventParticipant.joins(:player).exists?(event_id: event_id, players: { user_id: user_id })
    errors.add(:base, :plays_in_event) if plays
  end
end
