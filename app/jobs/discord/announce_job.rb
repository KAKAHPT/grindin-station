# frozen_string_literal: true

module Discord
  # Posts one of the bot's own messages (Discord::Announcement) in a league's channel, in the link's language.
  # Nothing when the module is off, the bot is not set up on this site, or the league has no ready channel.
  class AnnounceJob < ApplicationJob
    KINDS = %w[standings started closed cut expiring stale].freeze

    queue_as :default
    self.enqueue_after_transaction_commit = true # a worker must see the change that asked for it
    retry_on Discord::RateLimited, Discord::Unavailable, attempts: 5, wait: :polynomially_longer

    def self.later(league, kind, record_id = nil)
      return unless KINDS.include?(kind) && Discord.posting_to?(league)

      perform_later(league.id, kind, record_id)
    end

    def perform(league_id, kind, record_id = nil)
      return unless KINDS.include?(kind)

      league = League.find_by(id: league_id)
      return unless Discord.posting_to?(league)

      link = league.discord_link
      announcement = Announcement.new(league)
      args = [kind, record_id].compact
      message = I18n.with_locale(link.language) { announcement.public_send(*args) }
      Client.new.post_message(link.channel_id, message) if message
    end
  end
end
