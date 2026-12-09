# frozen_string_literal: true

# An event a player keeps to follow it before registering (owner, 2026-12-09): it shows on the Saved tab of
# /my-events and the bell tells them when registration opens, when few places are left and when a date to be
# announced is set (SavedEvents::Notify). notified: the notice kinds already sent for this save.
class SavedEvent < ApplicationRecord
  belongs_to :user
  belongs_to :event

  validates :event_id, uniqueness: { scope: :user_id }
end
