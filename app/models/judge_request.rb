# frozen_string_literal: true

# Someone asking for the Judge badge (judge profile phase 1, 2026-12-09): a certified judge (Judge Foundry, IJP,
# other) or a community judge with a reference. A site admin approves, declines or later revokes it on /admin/judges
# (Judges::Approve, Decline, Revoke); the approved state is copied to the user's judge_* columns. One pending request
# per user; a declined user may ask again WAIT after the decision.
class JudgeRequest < ApplicationRecord
  KINDS = %w[certified community].freeze
  PROGRAMMES = %w[judge_foundry ijp other].freeze
  WAIT = 30.days
  EXPERIENCE_LENGTH = 30..1000

  belongs_to :user
  belongs_to :decided_by, class_name: "User", optional: true

  normalizes :country, with: ->(c) { c.strip.upcase.presence }
  normalizes :experience, with: ->(text) { text.strip }
  normalizes :level, :credential, :reference, :languages, with: ->(text) { text.squish.presence }

  before_validation :drop_other_kinds_answers

  validates :kind, inclusion: { in: KINDS }
  with_options if: :certified? do
    validates :programme, inclusion: { in: PROGRAMMES }
    validates :level, presence: true, length: { maximum: 50 }
    validates :credential, presence: true, length: { maximum: 200 }
  end
  validates :reference, presence: true, length: { maximum: 200 }, if: :community?
  validates :experience, length: { in: EXPERIENCE_LENGTH }
  validates :country, format: { with: /\A[A-Z]{2}\z/ }
  validates :languages, length: { maximum: 100 }
  validates :accepted_conduct, acceptance: { accept: true }
  validates :decline_reason, length: { maximum: 300 }
  validate :may_ask, on: :create

  scope :pending, -> { where(approved_at: nil, declined_at: nil) }
  scope :approved, -> { where.not(approved_at: nil).where(revoked_at: nil) }
  scope :declined, -> { where.not(declined_at: nil) }
  scope :revoked, -> { where.not(revoked_at: nil) }

  def pending? = approved_at.nil? && declined_at.nil?
  def approved? = approved_at.present? && revoked_at.nil?
  def certified? = kind == "certified"
  def community? = kind == "community"

  private

  # The form hides the other kind's fields but still sends them: keep only the chosen kind's answers.
  def drop_other_kinds_answers
    if community?
      self.programme = self.level = self.credential = nil
    elsif certified?
      self.reference = nil
    end
  end

  # One pending request at a time; after a decline, not before WAIT has passed.
  def may_ask
    return if user.nil?

    errors.add(:base, :already_pending) if user.judge_requests.pending.exists?
    allowed_at = user.judge_request_allowed_at
    errors.add(:base, :wait, date: I18n.l(allowed_at.to_date, format: :long)) if allowed_at
  end
end
