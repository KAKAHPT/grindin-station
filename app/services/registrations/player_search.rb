# frozen_string_literal: true

module Registrations
  # The Add player dialog's lookup, a few rows, each with whether that player is already in the event.
  # Mode "email" matches the full, normalised address only (the organizer must know it; substrings would let a
  # roster harvest the whole directory). Mode "name" matches the name by substring, shows only the first letter and
  # the domain of the e-mail, and leaves private profiles out unless they are already in the event (People::Search:
  # any part of the name, the @handle, or one letter wrong).
  class PlayerSearch
    MIN_LENGTH = { "name" => 2, "email" => 3 }.freeze

    # "r…@example.com": enough to tell two people of one name apart, never the address.
    def self.masked(email)
      local, domain = email.split("@", 2)
      "#{local.first}…@#{domain}"
    end

    def initialize(event, mode:, text:)
      @event = event
      @text = text.to_s.strip
      @mode = MIN_LENGTH.key?(mode) ? mode : mode_of(@text)
    end

    def call
      return [] if @text.length < MIN_LENGTH[@mode]

      in_event = @event.event_participants.pluck(:player_id).to_set
      users.map { |user| row(user, in_event) }
    end

    private

    # One field for both: an e-mail has something before its @, a handle has not.
    def mode_of(text) = text.match?(/\S@/) ? "email" : "name"

    def users
      scope = User.where(anonymized_at: nil).joins(:player).preload(:player, WhoHelper::AVATAR)
      return scope.where(email_address: @text.downcase).limit(1) if @mode == "email"

      People::Search.call(scope.where("users.visibility <> 'private' OR players.id IN (?)", in_event_ids), @text)
    end

    def in_event_ids
      @in_event_ids ||= @event.event_participants.pluck(:player_id)
    end

    def row(user, in_event)
      { player_id: user.player.id, name: user.name, handle: user.handle, email: shown_email(user),
        in_event: in_event.include?(user.player.id), user: user }
    end

    def shown_email(user) = @mode == "email" ? user.email_address : self.class.masked(user.email_address)
  end
end
