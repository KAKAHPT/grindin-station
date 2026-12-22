# frozen_string_literal: true

module Follows
  # An event just open to everyone, or a collaboration just accepted: its followers are told (Follows::NewEvent).
  class NewEventJob < ApplicationJob
    queue_as :default

    def perform(subject)
      subject.is_a?(EventCollaboration) ? NewEvent.joined(subject) : NewEvent.announce(subject)
    end
  end
end
