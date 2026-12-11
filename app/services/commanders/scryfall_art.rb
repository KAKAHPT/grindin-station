# frozen_string_literal: true

require "net/http"

module Commanders
  # Finds the card behind a typed commander name on Scryfall: each partner ("Kraum / Tymna", "Kraum + Tymna")
  # is searched among cards that can be a commander, the most played one (EDHREC order) first, so a short name
  # like "Kinnan" picks Kinnan, Bonder Prodigy. Returns { card_names:, art_urls:, artists:, colors: } (only the
  # partners found; colors = their colour identities together, in W U B R G order) or nil when none is found.
  # Raises on network errors so the job can try again later.
  class ScryfallArt
    SEARCH = URI("https://api.scryfall.com/cards/search")
    HEADERS = { "User-Agent" => "GrindinStation/1.0", "Accept" => "application/json" }.freeze
    PAUSE = 0.1 # Scryfall asks for 50-100 ms between requests
    COLORS = %w[W U B R G].freeze

    def self.call(name) = new.call(name)

    def call(name)
      cards = name.to_s.split(%r{\s*[/+&]\s*}).map(&:strip).reject(&:empty?).first(2).filter_map { |part| card(part) }
      return if cards.empty?

      { card_names: cards.pluck(:name), art_urls: cards.pluck(:art), artists: cards.pluck(:artist),
        colors: COLORS & cards.flat_map { |found| found[:colors] } }
    end

    private

    def card(part)
      sleep(PAUSE)
      data = search(part).fetch("data", []).first or return
      images = data["image_uris"] || data.dig("card_faces", 0, "image_uris") or return
      { name: data["name"], art: images["art_crop"], artist: data["artist"].to_s,
        colors: Array(data["color_identity"]) }
    end

    def search(part)
      uri = SEARCH.dup
      query = %(name:"#{part.delete('"')}" is:commander legal:commander)
      uri.query = URI.encode_www_form(q: query, order: "edhrec")
      response =
        Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 5) do |http|
          http.get(uri.request_uri, HEADERS)
        end
      return {} if response.is_a?(Net::HTTPNotFound) # no card matches

      response.value # raises on other failures
      JSON.parse(response.body)
    end
  end
end
