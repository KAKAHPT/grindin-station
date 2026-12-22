# frozen_string_literal: true

require "net/http"

module Discord
  # The only class that talks to Discord's REST API. The bot token goes only into the Authorization header.
  class Client
    HOST = "discord.com"
    BASE = "/api/v10"
    TIMEOUT = 8
    USER_AGENT = "DiscordBot (https://github.com/KAKAHPT/grindin-station, 1)"
    NETWORK_ERRORS = [Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET,
                      Errno::EHOSTUNREACH, Errno::ETIMEDOUT, EOFError, Net::HTTPBadResponse,
                      OpenSSL::SSL::SSLError].freeze

    # Global commands of the application, all at once (Discord replaces the whole list).
    def put_commands(list) = call(Net::HTTP::Put, "/applications/#{app}/commands", list)

    # files: [{ name:, data: }] are sent with the message (multipart), named in the payload as attachment://name.
    def post_message(channel_id, payload, files: [])
      call(Net::HTTP::Post, "/channels/#{id(channel_id)}/messages", payload, files: files)
    end

    def edit_message(channel_id, message_id, payload, files: [])
      call(Net::HTTP::Patch, "/channels/#{id(channel_id)}/messages/#{id(message_id)}", payload, files: files)
    end

    # A Discord user's public details (username), asked with the bot's token (PlayerNames).
    def user(user_id) = call(Net::HTTP::Get, "/users/#{id(user_id)}")

    def guild_roles(guild_id) = call(Net::HTTP::Get, "/guilds/#{id(guild_id)}/roles")

    def guild_channels(guild_id) = call(Net::HTTP::Get, "/guilds/#{id(guild_id)}/channels")

    # The answer to a deferred interaction, through its webhook (the interaction token is its own credential).
    def edit_interaction(token, payload, files: [])
      call(Net::HTTP::Patch, "/webhooks/#{app}/#{ERB::Util.url_encode(token)}/messages/@original", payload,
           files: files)
    end

    # Add to Discord's answer: the code is exchanged with the application's secret, and Discord's reply names the
    # server the bot was added to (the guild_id in the callback address is the browser's word, never trusted).
    def install_guild(code, redirect_uri)
      form = { client_id: Discord.application_id, client_secret: Discord.client_secret,
               grant_type: "authorization_code", code: code.to_s, redirect_uri: redirect_uri }
      call(Net::HTTP::Post, "/oauth2/token", form: form)["guild"]
    end

    private

    def call(verb, path, payload = nil, form: nil, files: []) # rubocop:disable Metrics/AbcSize
      response = request(verb, path, payload, form, files)
      body = parse(response.body)
      status = response.code.to_i
      return body if status.between?(200, 299)
      raise RateLimited, retry_after(response, body) if status == 429
      raise Unavailable, "Discord is unavailable (status #{status})" if status >= 500

      raise Refused.new(status, body.is_a?(Hash) ? body["code"] : nil)
    rescue *NETWORK_ERRORS => e
      raise Unavailable, "Discord is unavailable (#{e.class.name})"
    end

    def request(verb, path, payload, form, files) # rubocop:disable Metrics/MethodLength -- one request and Discord's answers to it
      request = verb.new(BASE + path)
      request["User-Agent"] = USER_AGENT
      if form
        request.set_form_data(form)
      else
        request["Authorization"] = "Bot #{Discord.bot_token}"
      end
      if files.any? then attach(request, payload, files)
      elsif payload
        request["Content-Type"] = "application/json"
        request.body = payload.to_json
      end
      connection.start { |http| http.request(request) }
    end

    # Discord's multipart form, built whole (a fixed body, no chunked stream): the message as payload_json, then
    # files[0], files[1]… (PNG pictures named by this app, never by a user).
    def attach(request, payload, files)
      boundary = "grindin-#{SecureRandom.hex(16)}"
      parts = [part(boundary, %(name="payload_json"), "application/json", payload.to_json)]
      files.each_with_index do |file, index|
        disposition = %(name="files[#{index}]"; filename="#{file.fetch(:name)}")
        parts << part(boundary, disposition, "image/png", file.fetch(:data))
      end
      request["Content-Type"] = "multipart/form-data; boundary=#{boundary}"
      request.body = parts.join.b + "--#{boundary}--\r\n".b
    end

    def part(boundary, disposition, type, data)
      head = "--#{boundary}\r\nContent-Disposition: form-data; #{disposition}\r\nContent-Type: #{type}\r\n\r\n"
      head.b + data.to_s.b + "\r\n".b
    end

    # One request per call: Net::HTTP would resend a failed request by itself (max_retries 1).
    def connection
      Net::HTTP.new(HOST, 443).tap do |http|
        http.use_ssl = true
        http.open_timeout = TIMEOUT
        http.read_timeout = TIMEOUT
        http.max_retries = 0
      end
    end

    def parse(body)
      body.to_s.empty? ? {} : JSON.parse(body)
    rescue JSON::ParserError
      {}
    end

    def retry_after(response, body)
      seconds = body.is_a?(Hash) ? body["retry_after"] : nil
      (seconds || response["Retry-After"] || 1).to_f
    end

    def app = id(Discord.application_id)

    # Discord ids are numbers (snowflakes): nothing else goes into a path.
    def id(value)
      value.to_s.match?(/\A\d{1,25}\z/) ? value.to_s : raise(ArgumentError, "not a Discord id")
    end
  end
end
