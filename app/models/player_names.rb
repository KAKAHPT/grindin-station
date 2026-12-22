# frozen_string_literal: true

# How an event names its players (owner, 2026-12-22; `events.player_names`): the account's name (default), the
# Discord username, or both ("Name / username"). A player without Discord keeps the name. The event's mode and its
# players' Discord names are read once per event per request (`Current.player_names`), so a page of rows costs two
# queries at most, none with Name.
module PlayerNames
  MODES = %w[name discord both].freeze

  def self.label(participant)
    real = participant.real_name
    handle = shown_handle(participant)
    return real unless handle

    mode_for(participant) == "discord" ? handle : "#{real} / #{handle}"
  end

  # The Discord username this event shows for the participant, or nil (Name, or no Discord linked).
  def self.shown_handle(participant)
    return if mode_for(participant) == "name"

    handles_for(participant.event_id)[participant.player&.user_id].presence
  end

  # The loaded event when there is one (it holds the latest choice), else one read per request.
  def self.mode_for(participant)
    return participant.event.player_names if participant.association(:event).loaded? && participant.event

    cache[[:mode, participant.event_id]] ||= Event.where(id: participant.event_id).pick(:player_names) || "name"
  end

  # user id → Discord username, for every player of the event who linked Discord.
  def self.handles_for(event_id)
    cache[[:handles, event_id]] ||= Identity.where(provider: "discord")
      .joins("JOIN players ON players.user_id = identities.user_id")
      .joins("JOIN event_participants ON event_participants.player_id = players.id")
      .where(event_participants: { event_id: event_id }).where.not(name: [nil, ""])
      .pluck(:user_id, :name).to_h
  end

  def self.cache = (Current.player_names ||= {})
end
