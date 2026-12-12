# frozen_string_literal: true

# A judge's note about a player or a table of an event (Judge Center, 2026-12-12). Seen only by the event's
# organizers and judges; never edited. The round and table numbers are kept, so a note outlives its table.
class JudgeNote < ApplicationRecord
  MAX_LENGTH = 1000

  belongs_to :event
  belongs_to :user, optional: true
  belongs_to :event_participant, optional: true
  belongs_to :pod, optional: true

  normalizes :body, with: ->(body) { body.to_s.strip }

  validates :body, presence: true, length: { maximum: MAX_LENGTH }
  validate :about_someone, on: :create
  validate :inside_the_event, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  private

  def about_someone
    errors.add(:base, :blank) if event_participant_id.nil? && pod_id.nil?
  end

  def inside_the_event
    errors.add(:event_participant, :invalid) if event_participant && event_participant.event_id != event_id
    errors.add(:pod, :invalid) if pod && pod.round.event_id != event_id
  end
end
