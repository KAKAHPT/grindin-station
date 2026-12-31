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
end
