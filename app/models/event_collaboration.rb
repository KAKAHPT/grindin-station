# frozen_string_literal: true

# An organization asked to organize an event together with its owner (owner, 2026-12-21), like a circuit's partners.
# pending → accepted | declined; ended when the owner removes it or the organization leaves (the row stays, so the
# notices keep their subject; inviting again reuses it). Written only through Collaborations::Invite / Answer / End.
class EventCollaboration < ApplicationRecord
  STATES = %w[pending accepted declined ended].freeze

  belongs_to :event
  belongs_to :event_organizer
  belongs_to :invited_by, class_name: "User", optional: true
  # The organizer access the acceptance gave (nil without one, or when they were already on the Staff).
  belongs_to :event_staff, optional: true

  validates :state, inclusion: { in: STATES }

  scope :accepted, -> { where(state: "accepted") }
  scope :pending, -> { where(state: "pending") }
  scope :live, -> { where(state: %w[pending accepted]) }

  STATES.each { |name| define_method(:"#{name}?") { state == name } }

  # The organization's account is usable: not suspended, its person not removed.
  def organization_active?
    !event_organizer.suspended? && event_organizer.user.present? && !event_organizer.user.anonymized?
  end
end
