# frozen_string_literal: true

# A generic in-app notice for one user (judge call, result pending, round published, ...).
class Notification < ApplicationRecord
  belongs_to :user
  belongs_to :subject, polymorphic: true, optional: true

  scope :unread, -> { where(read_at: nil) }

  validates :kind, presence: true

  # The person's bell follows at once, on any page (notices written with insert_all call the job themselves).
  after_create_commit { Notifications::BroadcastCountJob.perform_later([user_id]) }
end
