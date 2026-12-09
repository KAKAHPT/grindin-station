# frozen_string_literal: true

require "net/http"

module Moxfield
  # Reads one deck from Moxfield's API and turns it into the snapshot the site stores (string keys, see the spec).
  # The user agent goes only into the request header: error messages carry the status, never the header or the body.
  class Client
    HOST = "api2.moxfield.com"
    TIMEOUT = 10
    NETWORK_ERRORS = [Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET,
                      Errno::EHOSTUNREACH, Errno::ETIMEDOUT, EOFError, Net::HTTPBadResponse, OpenSSL::SSL::SSLError,
                      JSON::ParserError].freeze
    # An answer that is not the deck shape we know (Moxfield changed it, a proxy page): unavailable, never a crash.
    SHAPE_ERRORS = [TypeError, NoMethodError, KeyError].freeze
    SCRYFALL_ID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

    def self.fetch(public_id) = new.fetch(public_id)

    def fetch(public_id)
      response = request(public_id)
      case response.code.to_i
      when 200 then snapshot(public_id, JSON.parse(response.body))
      when 404 then raise Unreadable, "Moxfield could not read the deck (status 404)"
      else raise Unavailable, "Moxfield is unavailable (status #{response.code.to_i})"
      end
    rescue *NETWORK_ERRORS, *SHAPE_ERRORS => e
      raise Unavailable, "Moxfield is unavailable (#{e.class.name})"
    end

    private

    def request(public_id)
      http = Net::HTTP.new(HOST, 443)
      http.use_ssl = true
      http.open_timeout = TIMEOUT
      http.read_timeout = TIMEOUT
      get = Net::HTTP::Get.new("/v3/decks/all/#{ERB::Util.url_encode(public_id)}")
      get["User-Agent"] = Moxfield.user_agent
      get["Accept"] = "application/json"
      http.request(get)
    end

    def snapshot(public_id, data) # rubocop:disable Metrics/AbcSize
      boards = data.fetch("boards", {})
      commanders = entries(boards["commanders"])
      cards = rows(entries(boards["mainboard"]))
      { "moxfield_id" => public_id, "name" => data["name"].to_s, "url" => Moxfield.deck_url(public_id),
        "commanders" => commanders.map { |entry| entry.dig("card", "name") },
        "commander_scryfall_ids" => commanders.filter_map { |entry| scryfall_id(entry) },
        "color_identity" => colors(data["colorIdentity"]),
        "card_count" => cards.sum { |card| card["quantity"] } + commanders.sum { |entry| entry["quantity"].to_i },
        "cards" => cards, "sideboard" => rows(entries(boards["sideboard"])),
        "moxfield_updated_at" => data["lastUpdatedAtUtc"] }
    end

    # Goes into a CSS url() on the profile and the Player path: only Scryfall's uuid shape.
    def scryfall_id(entry) = entry.dig("card", "scryfall_id").to_s[SCRYFALL_ID]

    def entries(board) = (board || {}).fetch("cards", {}).values

    def rows(entries)
      rows =
        entries.map do |entry|
          { "name" => entry.dig("card", "name").to_s, "quantity" => entry["quantity"].to_i,
            "group" => group(entry.dig("card", "type_line")) }
        end
      rows.sort_by { |row| row["name"] }
    end

    def group(type_line)
      front = type_line.to_s.split("//").first.to_s
      GROUPS.find { |name| front.include?(name) } || "Other"
    end

    def colors(identity)
      letters = Array(identity).map(&:to_s)
      "WUBRG".chars.select { |letter| letters.include?(letter) }.join.presence || "C"
    end
  end
end
