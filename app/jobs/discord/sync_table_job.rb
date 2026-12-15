# frozen_string_literal: true

module Discord
  # Keeps a league table's one message in the league's Discord channel: posted the first time, edited afterwards
  # (whether the change came from Discord or from the site), posted again if someone deleted it. One run per table
  # at a time, so two quick changes never post two messages.
  class SyncTableJob < ApplicationJob
    GONE = [10_003, 10_008].freeze # unknown channel, unknown message

    queue_as :default
    self.enqueue_after_transaction_commit = true # a worker must see the change that asked for it
    limits_concurrency to: 1, key: ->(table_id) { "discord-table-#{table_id}" }, duration: 2.minutes
    retry_on Discord::RateLimited, Discord::Unavailable, attempts: 5, wait: :polynomially_longer

    # Called after a table, one of its seats or its game changed. Nothing when the module is off, the bot is not set
    # up on this site, or the league has no Discord channel.
    def self.later(table)
      return if table.nil? || !Features.on?(:discord) || !Discord.configured?
      return unless table.league&.discord_link&.ready?

      perform_later(table.id)
    end

    def perform(table_id)
      table = LeagueTable.includes(:league).find_by(id: table_id) or return
      link = table.league.discord_link
      return unless link&.ready? && Features.on?(:discord) && Discord.configured?

      message = TableMessage.for(table, locale: link.language)
      edited = edit(table, message)
      post(table, link, message) unless edited
      call_players(table, link, message, edited)
    end

    private

    def client = @client ||= Client.new

    def edit(table, message)
      return false if table.discord_message_id.blank? || table.discord_channel_id.blank?

      client.edit_message(table.discord_channel_id, table.discord_message_id, message.except(:files),
                          files: message.fetch(:files, []))
      true
    rescue Discord::Refused => e
      raise unless e.status == 404 || GONE.include?(e.code)

      false
    end

    # A full table's four are called once. A message posted with their mentions already pinged them; mentions added
    # to an existing message by an edit ping nobody, so then a short reply to the table's message calls them.
    def call_players(table, link, message, edited)
      users = message.dig(:allowed_mentions, :users)
      return if table.discord_called_at || users.blank?

      if edited
        text = I18n.with_locale(link.language) { I18n.t("discord.table.playing.call") }
        client.post_message(link.channel_id, { content: "#{message[:content]} #{text}",
                                               allowed_mentions: { parse: [], users: users },
                                               message_reference: { message_id: table.discord_message_id,
                                                                    fail_if_not_exists: false } })
      end
      table.update_columns(discord_called_at: Time.current) # rubocop:disable Rails/SkipsModelValidations -- no new sync for its own bookkeeping
    end

    def post(table, link, message)
      answer = client.post_message(link.channel_id, message.except(:files), files: message.fetch(:files, []))
      table.update_columns(discord_message_id: answer["id"].to_s, discord_channel_id: link.channel_id) # rubocop:disable Rails/SkipsModelValidations -- no new sync for its own bookkeeping
    end
  end
end
