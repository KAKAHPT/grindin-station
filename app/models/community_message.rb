# frozen_string_literal: true

# What an organizer wrote to people who played their tournaments; each gets it as a notification
# (Community::SendMessage).
class CommunityMessage < ApplicationRecord
  MAX_LENGTH = 300

  belongs_to :event_organizer
  belongs_to :user, optional: true
  has_many :notifications, as: :subject, dependent: :delete_all

  normalizes :body, with: ->(body) { body.to_s.squish }

  validates :body, presence: true, length: { maximum: MAX_LENGTH }
end
