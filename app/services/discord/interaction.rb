# frozen_string_literal: true

module Discord
  # One signed interaction from Discord (a slash command or a button press), read: which command and options, the
  # server, channel and person, their roles and their Discord language. Everything here comes from Discord's signed
  # payload; base_url is this site's address (for links in the answers).
  class Interaction
    COMMAND = 2
    COMPONENT = 3

    attr_reader :payload, :base_url

    def initialize(payload, base_url:)
      @payload = payload
      @base_url = base_url
    end

    def type = payload["type"]
    def command = payload.dig("data", "name").to_s
    def custom_id = payload.dig("data", "custom_id").to_s
    def token = payload["token"].to_s
    def guild_id = payload["guild_id"].to_s
    def channel_id = (payload["channel_id"] || payload.dig("channel", "id")).to_s
    def user_id = member.dig("user", "id").to_s
    def role_ids = Array(member["roles"]).map(&:to_s)

    # The command's options by name (slash commands have no nesting here).
    def option(name)
      Array(payload.dig("data", "options")).find { |opt| opt["name"] == name.to_s }&.dig("value")
    end

    # The person's Discord language as one of the site's (pt-BR → pt, es-ES / es-419 → es), else English.
    def locale
      code = payload["locale"].to_s
      return :pt if code.start_with?("pt")
      return :es if code.start_with?("es")

      :en
    end

    private

    def member = payload["member"].is_a?(Hash) ? payload["member"] : {}
  end
end
