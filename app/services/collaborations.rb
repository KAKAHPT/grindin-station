# frozen_string_literal: true

# Organizations organizing an event together (owner, 2026-12-21): Invite, Answer, End. Each refusal raises Refused
# with a key read from organizer.collaborations.refused.<key>.
module Collaborations
  class Refused < StandardError; end

  extend self

  def refuse!(key) = raise(Refused, key)

  # The person who acts for the organization (its account's user).
  def person(collaboration) = collaboration.event_organizer.user

  # The person who acts for the event: the owner's user.
  def host_person(collaboration) = collaboration.event.event_organizer&.user
end
