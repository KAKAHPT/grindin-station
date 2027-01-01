# frozen_string_literal: true

# What a judge says about a table being played: they are watching it (and why), or nobody is there. Over once ended_at
# is set; seen only by the event's organizers and judges.
class JudgeMark < ApplicationRecord
  KINDS = %w[watching nobody].freeze
  REASONS = %w[slow_play last_tables problem].freeze

  belongs_to :event
  belongs_to :pod
  belongs_to :user, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :reason, inclusion: { in: REASONS }, allow_nil: true
  validates :reason, absence: true, unless: -> { kind == "watching" }

  scope :open, -> { where(ended_at: nil) }

  # A judge is at one table at a time: going to this one (nil: to a player without a table) ends the watch they had at
  # any other.
  def self.leave_for(pod_id, event_id:, user_id:)
    now = Time.current
    open.where(kind: "watching", event_id: event_id, user_id: user_id).where.not(pod_id: pod_id)
      .update_all(ended_at: now, updated_at: now) # rubocop:disable Rails/SkipsModelValidations
  end
end
