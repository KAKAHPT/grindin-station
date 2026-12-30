# frozen_string_literal: true

require "net/http"

module Events
  # Where an address is on the map (OpenStreetMap's Nominatim). The whole address is looked for in the event's country,
  # then anywhere, since the country may not be the right one. The map does not know most shops, so it is then asked
  # again without its first parts, down to the town ("Shop, Street 5, Porto" → "Street 5, Porto" → "Porto"). A part
  # alone must be a town: a street by itself could be in any.
  class Place
    # The service refused, broke or did not answer: nothing is known about the address.
    class Unavailable < StandardError; end

    ADDRESS = URI("https://nominatim.openstreetmap.org/search").freeze
    SHORTER = 3 # questions with less than the whole address, at most
    TOWNS = %w[city town village hamlet municipality borough suburb quarter neighbourhood city_district district
               locality postcode].freeze
    # Too wide to be where an event is.
    WIDE = %w[continent country state region archipelago].freeze
    ONLINE = /\A(?:online|discord|spelltable|webcam)\b/i
    BROKEN = [JSON::ParserError, SocketError, SystemCallError, Timeout::Error, OpenSSL::SSL::SSLError, EOFError].freeze
    HEADERS = { "User-Agent" => "Grindin Station webapp backend", "Referrer" => "https://grindin-station.example",
                "Content-type" => "application/json; charset=UTF-8" }.freeze

    # After a refusal the service is left alone for a while.
    DOWN = "events/place/down"
    def self.down! = Rails.cache.write(DOWN, true, expires_in: 3.hours)
    def self.down? = Rails.cache.exist?(DOWN)

    # pause: seconds before each question (Nominatim takes one a second).
    def initialize(address, country, pause: 1.1)
      @parts = address.to_s.split(",").map(&:strip).compact_blank
      @country = country.presence&.downcase
      @pause = pause
    end

    # An RGeo point, or nil when nothing was found.
    def point
      questions.each do |parts, country, town|
        found = ask(parts.join(", "), country, town: town)
        return found if found
      end
      nil
    end

    private

    # [the parts asked for, the country, whether only a town will do]
    def questions
      return [] if @parts.empty? || (@parts.one? && @parts.first.match?(ONLINE))
      return [[@parts, nil, false]] unless @country

      shorter = (1...@parts.size).last(SHORTER).map { |from| [@parts.drop(from), @country, from == @parts.size - 1] }
      [[@parts, @country, false], [@parts, nil, @parts.one?], *shorter]
    end

    def ask(query, country, town:)
      sleep(@pause) if @pause.positive?
      answer = search({ limit: 1, format: "jsonv2", q: query, countrycodes: country }.compact).first
      return unless answer && (town ? TOWNS.include?(answer["addresstype"]) : WIDE.exclude?(answer["addresstype"]))

      RGeo::Geographic.spherical_factory(srid: 4326).point(answer["lon"].to_f, answer["lat"].to_f)
    end

    def search(params)
      answer = get("#{ADDRESS.path}?#{URI.encode_www_form(params)}")
      found = JSON.parse(answer.body) if answer.is_a?(Net::HTTPOK)
      found.is_a?(Array) ? found : raise(Unavailable, "Nominatim answered #{answer.code}")
    rescue *BROKEN => e
      raise Unavailable, e.class.name
    end

    def get(path)
      Net::HTTP.start(ADDRESS.host, ADDRESS.port, use_ssl: true, open_timeout: 10, read_timeout: 10) do |http|
        http.get(path, HEADERS)
      end
    end
  end
end
