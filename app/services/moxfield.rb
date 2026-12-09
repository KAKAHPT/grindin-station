# frozen_string_literal: true

# Moxfield decks (2026-12-09, docs/superpowers/specs/2026-12-09-moxfield-decks-design.md). Moxfield's terms: at most
# one request per second from our IP (staging and production share it), the user agent kept secret on the server,
# the feature free for everyone. Without MOXFIELD_USER_AGENT the import is off and the site keeps the plain link field.
module Moxfield
  class Error < StandardError; end
  # A private deck and a missing deck answer the same 404: the site cannot tell them apart.
  class Unreadable < Error; end
  # Moxfield down, Cloudflare's page, too many requests, a timeout: worth trying again later.
  class Unavailable < Error; end

  GROUPS = %w[Creature Planeswalker Battle Instant Sorcery Artifact Enchantment Land Other].freeze

  def self.user_agent = ENV["MOXFIELD_USER_AGENT"].to_s.strip.presence
  def self.enabled? = user_agent.present?

  # Seconds between two requests: 2 on the real site, 4 on staging (together under one a second), none in tests.
  def self.interval = Rails.env.test? ? 0 : live_interval
  def self.live_interval = defined?(Staging) && Staging.on? ? 4 : 2

  # After Moxfield fails to answer, registrations keep the plain link for a while instead of waiting for a copy.
  DOWN_KEY = "moxfield.down_until"
  DOWN_FOR = 10.minutes

  def self.mark_down! = SiteSetting.set(DOWN_KEY, DOWN_FOR.from_now.iso8601)
  def self.mark_up! = SiteSetting.where(key: DOWN_KEY).delete_all

  def self.down?
    until_time = SiteSetting.get(DOWN_KEY)
    until_time.present? && Time.zone.parse(until_time).future?
  end

  def self.public_id(link)
    path = link.to_s.strip[EventParticipant::MOXFIELD_DECK, 1] or return nil
    path[%r{/decks/([A-Za-z0-9_-]+)}, 1]
  end

  def self.deck_url(public_id) = "https://moxfield.com/decks/#{public_id}"
end
