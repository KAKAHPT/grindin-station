# frozen_string_literal: true

# A verified judge asks to judge an event. pending → accepted | declined by the event's owner, or withdrawn by the
# judge. Withdrawn, or accepted and off the Staff since, they may ask again (the same row); a decline is final.
# Written only through JudgeApplications::Apply / Withdraw / Decide.
class JudgeApplication < ApplicationRecord
  STATES = %w[pending accepted declined withdrawn].freeze
  MESSAGE = 300

  belongs_to :event
  belongs_to :user
  belongs_to :decided_by, class_name: "User", optional: true

  normalizes :message, with: ->(text) { text.gsub("\r\n", "\n").strip.presence }

  validates :state, inclusion: { in: STATES }
  validates :message, length: { maximum: MESSAGE }

  scope :pending, -> { where(state: "pending") }
  # What the owner still has to answer: never somebody who lost the badge or is on the staff by now.
  scope :waiting, lambda {
    pending.joins(:user).where.not(users: { judge_since: nil }).where(users: { blocked_at: nil })
      .where("NOT EXISTS (SELECT 1 FROM event_staff WHERE event_staff.event_id = judge_applications.event_id " \
             "AND event_staff.user_id = judge_applications.user_id)")
  }

  STATES.each { |name| define_method(:"#{name}?") { state == name } }
end
