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

  # Seconds between two requests: 2 on the real site, 4 on staging, none in tests.
  def self.interval = Rails.env.test? ? 0 : live_interval
  def self.live_interval = staging? ? 4 : 2

  # The real site and staging run on one VPS: one IP and one clock, but two databases, so neither sees the other's
  # last call. Time is cut into 3 s cycles: the real site starts a call only in the first 0.25 s of a cycle, staging
  # only in the 0.25 s from 1.5 s in. Any request of ours is then at least 1.25 s after any other (owner, 2026-12-09:
  # one a second, with a margin). The request goes out right at the start: the connection is opened before the wait.
  CYCLE = 3.0
  WINDOW = 0.25
  TURNS = { real: 0.0, staging: 1.5 }.freeze

  def self.turn_for(site) = TURNS.fetch(site)

  def self.turn
    if Rails.env.test?
      nil
    else
      turn_for(staging? ? :staging : :real)
    end
  end

  def self.staging? = defined?(Staging) && Staging.on?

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
