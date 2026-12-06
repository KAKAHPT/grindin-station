# frozen_string_literal: true

# A message from an event's staff to all its players (lunch break, report your results, …); each player with an
# account gets it as a notification (EventMessages::Send).
class EventMessage < ApplicationRecord
  MAX_LENGTH = 300

  belongs_to :event
  belongs_to :user
  has_many :notifications, as: :subject, dependent: :delete_all

  normalizes :body, with: ->(body) { body.to_s.squish }

  validates :body, presence: true, length: { maximum: MAX_LENGTH }
end
