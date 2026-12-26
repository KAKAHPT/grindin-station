# frozen_string_literal: true

module Feeds
  # A circuit for who has a key: {id, name, url, organizer, events: [as OrganizerEvents, newest first], standings:
  # [{rank, name, points, events (played), counted, best, profile}]}, the rows in the order of its page.
  class CircuitStandings
    def self.call(circuit, base_url:, profiles:) = new(circuit, base_url, profiles).to_h

    def initialize(circuit, base_url, profiles)
      @circuit = circuit
      @base_url = base_url
      @profiles = profiles
    end

    def to_h
      { id: @circuit.id, name: @circuit.name, url: "#{@base_url}/circuits/#{@circuit.id}",
        organizer: Feeds.organizer(@circuit.event_organizer), events: events, standings: standings }
    end

    private

    def events
      list = @circuit.events.visible_of_both.listed_in(@circuit).preload(cover_attachment: :blob)
      OrganizerEvents.new(@circuit.event_organizer, @base_url).rows(list.order(start_time: :desc).to_a)
    end

    def standings
      rows = @circuit.standings.preload(player: :user).to_a
      rows.map.with_index(1) { |standing, rank| row(standing, rank) }
    end

    def row(standing, rank)
      player = standing.player
      { rank: rank, name: player.name, points: number(standing.points), events: standing.events_count,
        counted: standing.events_counted, best: number(standing.best_result), profile: @profiles.of(player.user) }
    end

    # A decimal in the database would leave as a text ("1200.0"): 1200, or 62.5 after a split final.
    def number(value) = value && (value % 1).zero? ? value.to_i : value&.to_f
  end
end
