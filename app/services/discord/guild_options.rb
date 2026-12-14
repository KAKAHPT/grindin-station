# frozen_string_literal: true

module Discord
  # What the Discord tab offers for a server: its text channels and the roles a person can hold (Discord reads, cached
  # five minutes). `error` is set when Discord would not answer (bot removed, Discord down): the tab says so and
  # nothing can be saved.
  class GuildOptions
    TEXT_CHANNELS = [0, 5].freeze
    TTL = 5.minutes

    Option = Data.define(:id, :name)

    attr_reader :error

    def initialize(guild_id)
      @guild_id = guild_id
      @roles = read(:roles) { Discord::Client.new.guild_roles(guild_id) }
      @channels = read(:channels) { Discord::Client.new.guild_channels(guild_id) }
    end

    def ok? = error.nil?

    # The server's roles, highest first, without the roles of bots and integrations.
    def roles
      Array(@roles).reject { |role| role["managed"] }.sort_by { |role| -role["position"].to_i }
        .map { |role| Option.new(role["id"].to_s, role["name"].to_s) }
    end

    # Text and announcement channels, in the server's order.
    def channels
      Array(@channels).select { |channel| TEXT_CHANNELS.include?(channel["type"]) }
        .sort_by { |channel| channel["position"].to_i }
        .map { |channel| Option.new(channel["id"].to_s, channel["name"].to_s) }
    end

    def role?(id) = roles.any? { |role| role.id == id }

    def channel(id) = channels.find { |channel| channel.id == id }

    private

    def read(kind, &block)
      Rails.cache.fetch(["discord", "guild", @guild_id, kind], expires_in: TTL, &block)
    rescue Discord::Error => e
      @error = e
      nil
    end
  end
end
