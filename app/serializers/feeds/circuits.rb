# frozen_string_literal: true

module Feeds
  # An organizer's circuits for who has a key: {organizer: {handle, name}, circuits: [{id, name, url, season, starts_on,
  # ends_on, events}]}; events counts the ones its page lists.
  class Circuits
    def self.call(organizer, circuits:, base_url:)
      feed = new(circuits, base_url)
      { organizer: Feeds.organizer(organizer), circuits: circuits.map { |circuit| feed.row(circuit) } }
    end

    def initialize(circuits, base_url)
      @base_url = base_url
      events = Event.listed.visible_of_both.where(circuit_id: circuits.map(&:id)).group(:circuit_id)
      @counts = events.count
      @seasons = events.maximum(Arel.sql(Event::SEASON_SQL))
    end

    def row(circuit)
      { id: circuit.id, name: circuit.name, url: "#{@base_url}/circuits/#{circuit.id}", season: season(circuit),
        starts_on: circuit.starts_on, ends_on: circuit.ends_on, events: @counts.fetch(circuit.id, 0) }
    end

    private

    # As on its card: the organizer's dates, else the year of the latest event.
    def season(circuit) = circuit.season || @seasons[circuit.id]&.to_i&.to_s
  end
end
