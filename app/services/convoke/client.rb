# frozen_string_literal: true

require "net/http"

module Convoke
  # Asks Convoke for a private Commander game, bracket cEDH, competitive, with the table's Discord players in seat
  # order (ids and Discord names only, never an e-mail). Returns { url:, password: } or raises Convoke::Unavailable.
  class Client
    URI_BASE = URI("https://api.convoke.games/api/game/create-game")
    TIMEOUT = 8
    USER_AGENT = "GrindinStation (https://github.com/KAKAHPT/grindin-station)"
    NETWORK_ERRORS = [Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET,
                      Errno::EHOSTUNREACH, Errno::ETIMEDOUT, EOFError, Net::HTTPBadResponse,
                      OpenSSL::SSL::SSLError].freeze

    def create_game(table, link)
      answer = post(payload(table, link))
      url = answer["url"]
      raise Unavailable, "Convoke sent no usable link" unless Convoke.link?(url)

      { url: url, password: answer["password"].is_a?(String) ? answer["password"].first(100).presence : nil }
    end

    private

    def payload(table, link)
      players = discord_players(table)
      { isPublic: false, name: "Grindin #{table.league.name}".first(60), seatLimit: table.pod.seatings.size,
        format: "commander", **(table.league.cedh? ? { bracketLevel: "CEDH", competitiveMode: true } : {}),
        discordGuild: link.guild_id, discordChannel: link.channel_id, discordPlayers: players,
        language: Discord::LOCALE }
    end

    def discord_players(table) # rubocop:disable Metrics/AbcSize -- seat order, identities and names in one pass
      seatings = table.pod.seatings.includes(event_participant: :player).to_a
      user_ids = seatings.filter_map { |seating| seating.event_participant.player&.user_id }
      identities = Identity.where(provider: "discord", user_id: user_ids).index_by(&:user_id)
      seatings.filter_map do |seating|
        identity = identities[seating.event_participant.player&.user_id] or next
        { id: identity.uid, name: (identity.name.presence || seating.event_participant.name).first(32) }
      end
    end

    def post(body) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one request and its three ways to fail
      request = Net::HTTP::Post.new(URI_BASE)
      request["User-Agent"] = USER_AGENT
      request["x-api-key"] = Convoke.api_key
      request["Content-Type"] = "application/json"
      request.body = body.to_json
      response = connection.start { |http| http.request(request) }
      raise Unavailable, "Convoke answered #{response.code}" unless response.code.to_i.between?(200, 299)

      JSON.parse(response.body.to_s)
    rescue JSON::ParserError
      raise Unavailable, "Convoke answered no JSON"
    rescue *NETWORK_ERRORS => e
      raise Unavailable, "Convoke is unavailable (#{e.class.name})"
    end

    def connection
      Net::HTTP.new(URI_BASE.host, 443).tap do |http|
        http.use_ssl = true
        http.open_timeout = TIMEOUT
        http.read_timeout = TIMEOUT
        http.max_retries = 0
      end
    end
  end
end
