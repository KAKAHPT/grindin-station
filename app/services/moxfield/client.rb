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
    # One mana symbol of a cost ({2}, {U}, {W/U}, {U/P}, {X}…): anything else in the text is dropped.
    MANA_SYMBOL = %r{\{[0-9A-Z/]{1,5}\}}

    def self.fetch(public_id, before_send: nil) = new.fetch(public_id, before_send: before_send)

    # before_send (the throttle's go) runs once the connection is open, right before the one GET goes out.
    def fetch(public_id, before_send: nil)
      response = request(public_id, before_send)
      case response.code.to_i
      when 200 then snapshot(public_id, JSON.parse(response.body))
      when 404 then raise Unreadable, "Moxfield could not read the deck (status 404)"
      else raise Unavailable, "Moxfield is unavailable (status #{response.code.to_i})"
      end
    rescue *NETWORK_ERRORS, *SHAPE_ERRORS => e
      raise Unavailable, "Moxfield is unavailable (#{e.class.name})"
    end

    private

    def request(public_id, before_send)
      get = Net::HTTP::Get.new("/v3/decks/all/#{ERB::Util.url_encode(public_id)}")
      get["User-Agent"] = Moxfield.user_agent
      get["Accept"] = "application/json"
      connection.start do |http|
        before_send&.call
        http.request(get)
      end
    end

    # One request per call: Net::HTTP would send a failed GET a second time by itself (max_retries 1).
    def connection
      Net::HTTP.new(HOST, 443).tap do |http|
        http.use_ssl = true
        http.open_timeout = TIMEOUT
        http.read_timeout = TIMEOUT
        http.max_retries = 0
      end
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
          card = entry["card"]
          { "name" => card["name"].to_s, "quantity" => entry["quantity"].to_i, "group" => group(card["type_line"]),
            "scryfall_id" => scryfall_id(entry), "cmc" => mana_value(card["cmc"]), "mana_cost" => mana_cost(card) }
        end
      rows.sort_by { |row| row["name"] }
    end

    # My decks' card views (2026-12-09): a whole number when it is one, nil when Moxfield sends no number.
    def mana_value(cmc)
      return nil unless cmc.is_a?(Numeric)

      (cmc % 1).zero? ? cmc.to_i : cmc.to_f
    end

    # The cost as mana symbols only; a two-faced card has it on its faces, and the front face's is the one played.
    def mana_cost(card)
      cost = card["mana_cost"].presence || Array(card["card_faces"]).first.to_h["mana_cost"]
      cost.to_s.scan(MANA_SYMBOL).join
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
