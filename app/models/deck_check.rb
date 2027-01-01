# frozen_string_literal: true

# A judge checked a player's deck against the list they registered (Judge Center, 2026-12-12): all good, or a
# problem with what was wrong. Seen only by the event's organizers and judges; never edited.
class DeckCheck < ApplicationRecord
  OUTCOMES = %w[ok problem].freeze
  MAX_LENGTH = 1000

  belongs_to :event
  belongs_to :user, optional: true
  belongs_to :event_participant
  belongs_to :pod, optional: true

  # Why a check that was to give its table extra time (time_given, in minutes) gave none: :over or :had_time
  # (DeckChecks::Record).
  attr_accessor :no_time

  normalizes :body, with: ->(body) { body.to_s.strip.presence }

  validates :outcome, inclusion: { in: OUTCOMES }
  validates :body, presence: true, if: :problem?
  validates :body, length: { maximum: MAX_LENGTH }
  validate :inside_the_event, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  OUTCOMES.each { |outcome| define_method(:"#{outcome}?") { self.outcome == outcome } }

  private

  def inside_the_event
    errors.add(:event_participant, :invalid) if event_participant && event_participant.event_id != event_id
    errors.add(:pod, :invalid) if pod && pod.round.event_id != event_id
  end
end
