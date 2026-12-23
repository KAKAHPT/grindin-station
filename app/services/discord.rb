# frozen_string_literal: true

# The Grindin bot in a league's Discord channel (2026-12-14, module `discord`). Discord sends every command and
# button press to POST /discord/interactions (Discord::InteractionsController); the bot writes back through
# Discord's REST API (Discord::Client). The keys come only from ENV and never appear in a message or a log.
module Discord
  # The bot speaks English to everyone (owner, 2026-12-23), whatever the language of the site or of a person's Discord.
  LOCALE = :en

  def self.public_key = ENV["DISCORD_PUBLIC_KEY"].to_s.strip

  def self.bot_token = ENV["DISCORD_BOT_TOKEN"].to_s.strip

  def self.application_id = ENV["DISCORD_APPLICATION_ID"].to_s.strip

  # A name as plain text in a Discord message: markdown marks escaped, so a name never formats the channel.
  def self.escape(text) = text.to_s.gsub(/([\\*_~`|>#\[\]()-])/) { "\\#{Regexp.last_match(1)}" }

  # The same Discord application signs players in (OmniAuth); its secret finishes Add to Discord.
  def self.client_secret = ENV["DISCORD_CLIENT_SECRET"].to_s.strip

  # View Channel, Send Messages, Embed Links, Attach Files (the pictures), Read Message History, Mention roles.
  PERMISSIONS = (1 << 10) | (1 << 11) | (1 << 14) | (1 << 15) | (1 << 16) | (1 << 17)

  # Something Discord did not do. The message carries the status and Discord's numeric code, never Discord's own
  # words nor the bot token, so it can be logged and never reaches a player.
  class Error < StandardError; end

  # Discord asked to wait (429): retry_after seconds.
  class RateLimited < Error
    attr_reader :retry_after

    def initialize(retry_after)
      @retry_after = retry_after.to_f
      super("Discord rate limited (retry after #{@retry_after}s)")
    end
  end

  # Discord is down or did not answer (5xx, time-out, network).
  class Unavailable < Error; end

  # Discord refused the request (4xx): status and Discord's code (50001 = missing access, 10003 = unknown channel…).
  class Refused < Error
    attr_reader :status, :code

    def initialize(status, code)
      @status = status
      @code = code
      super("Discord refused (status #{status}, code #{code})")
    end
  end

  # The bot answers only on a site that has the application's keys.
  def self.configured? = [public_key, bot_token, application_id].none?(&:empty?)

  # Whether the bot may post in this league's channel: the module on, the bot set up, the channel ready.
  def self.posting_to?(league)
    Features.on?(:discord) && configured? && league.present? && !league.canceled? && league.discord_link&.ready? == true
  end
end
