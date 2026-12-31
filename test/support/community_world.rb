# frozen_string_literal: true

# An organizer with finished tournaments of theirs, for the tests of Organizer mode's Community: only the rows the page
# reads, no rounds played.
module CommunityWorld
  # An account with its player. country, visibility and the rest as given.
  def community_player(name, elo: nil, **attributes)
    user = User.create!(name: name, email_address: "p-#{SecureRandom.hex(4)}@example.com", password: "password123",
                        **attributes)
    EloRating.create!(player: user.player, rating: elo) if elo
    user.player
  end

  # A tournament finished on that day, its places taken in the given order: players, or a name for somebody added
  # without an account. registered: when they all signed up.
  def played(places, on: "2026-12-28", organizer: @organizer, registered: nil, **attributes)
    event = Tournament.create!(name: "Cup #{SecureRandom.hex(3)}", event_organizer: organizer, state: :draft,
                               start_time: "#{on} 10:00", end_time: "#{on} 20:00")
    places.each.with_index(1) do |who, place|
      entry(event, who, final_position: place, **{ created_at: registered }.compact)
    end
    event.update_columns(state: "finished", **attributes) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  def entry(event, who, **columns)
    who = Player.create!(key: "guest-#{SecureRandom.hex(6)}", guest_name: who) if who.is_a?(String)
    EventParticipant.create!(event: event, player: who, accepted_terms: true).tap do |entry|
      entry.update_columns(columns) if columns.any? # rubocop:disable Rails/SkipsModelValidations
    end
  end

  # A tournament of theirs taking registrations.
  def open_event(name = "Lisboa Invitational", organizer: @organizer, **attributes)
    Tournament.create!(name: name, event_organizer: organizer, state: :registration_open,
                       start_time: 30.days.from_now, end_time: 30.days.from_now + 8.hours, **attributes)
  end
end
