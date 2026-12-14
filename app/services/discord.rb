# frozen_string_literal: true

# The Grindin bot in a league's Discord channel (2026-12-14, module `discord`). Discord sends every command and
# button press to POST /discord/interactions (Discord::InteractionsController); the bot writes back through
# Discord's REST API (Discord::Client). The keys come only from ENV and never appear in a message or a log.
module Discord
  def self.public_key = ENV["DISCORD_PUBLIC_KEY"].to_s.strip

  def self.bot_token = ENV["DISCORD_BOT_TOKEN"].to_s.strip

  def self.application_id = ENV["DISCORD_APPLICATION_ID"].to_s.strip

  # The bot answers only on a site that has the application's keys.
  def self.configured? = [public_key, bot_token, application_id].none?(&:empty?)
end
