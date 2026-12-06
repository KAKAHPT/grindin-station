# frozen_string_literal: true

require "net/http"

module Commanders
  # Every card that can be a commander, by name, from Scryfall's search (paged, 175 cards a page). A two-faced card
  # is named by its front face, so no name holds a "/" (partners are joined with " / "). Raises on network errors.
  class ScryfallList
    SEARCH = URI("https://api.scryfall.com/cards/search")
    QUERY = "is:commander -is:digital"
    MAX_PAGES = 60

    def self.call = new.call

    def call
      uri = URI("#{SEARCH}?#{URI.encode_www_form(q: QUERY, unique: 'cards', order: 'name')}")
      names = []
      MAX_PAGES.times do
        page = get(uri)
        names.concat(page.fetch("data", []).map { |card| card["name"].to_s.split(" // ").first })
        break unless (uri = next_page(page))

        sleep(ScryfallArt::PAUSE)
      end
      names.compact_blank.uniq
    end

    private

    # The next page's address, nil on the last page; only ever Scryfall's own.
    def next_page(page)
      return unless page["has_more"] && page["next_page"]

      uri = URI(page["next_page"])
      raise ArgumentError, "unexpected page address" unless uri.host == SEARCH.host && uri.scheme == "https"

      uri
    end

    def get(uri)
      response =
        Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) do |http|
          http.get(uri.request_uri, ScryfallArt::HEADERS)
        end
      response.value
      JSON.parse(response.body)
    end
  end
end
