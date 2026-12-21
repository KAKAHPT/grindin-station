# frozen_string_literal: true

# An address an event had before its organizer changed it (EventLink): it still leads to the event.
class EventOldSlug < ApplicationRecord
  belongs_to :event
end
