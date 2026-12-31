# frozen_string_literal: true

# An organizer's invitation of one account to an event. In an invitation-only one (Event#invitation_only) the invited
# user may register themselves and everyone else is refused (Registrations::Enroll); in any other (Community::Invite) it
# is only the e-mail and the mark. from_community: sent from there, by an organizer who may not know the e-mail.
class EventInvitation < ApplicationRecord
  belongs_to :event
  belongs_to :user
  belongs_to :invited_by, class_name: "User", optional: true

  validates :user_id, uniqueness: { scope: :event_id }

  # Not answered "I can't go" (declined_at, 2026-12-17).
  scope :standing, -> { where(declined_at: nil) }

  def declined? = declined_at.present?
end
