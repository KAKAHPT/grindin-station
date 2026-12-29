# frozen_string_literal: true

module Follows
  # An event just open to everyone, or a collaboration just accepted: its followers are told (Follows::NewEvent), then
  # the people who saved the event's circuit (Circuits::NewEvent).
  class NewEventJob < ApplicationJob
    queue_as :default

    def perform(subject)
      return NewEvent.joined(subject) if subject.is_a?(EventCollaboration)

      NewEvent.announce(subject)
      Circuits::NewEvent.announce(subject)
    end
  end
end
