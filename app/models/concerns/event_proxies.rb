# frozen_string_literal: true

# Whether an event takes proxies: how many (the whole deck or some of it) and its policy in the organizer's words.
# With proxy_friendly off its page says nothing about them.
module EventProxies
  extend ActiveSupport::Concern

  PROXIES = %w[full partial].freeze
  PROXY_POLICY = 500

  included do
    normalizes :proxy_policy, with: ->(text) { text.gsub("\r\n", "\n").strip.presence }
    validates :proxies, inclusion: { in: PROXIES }
    validates :proxy_policy, length: { maximum: PROXY_POLICY }
  end
end
