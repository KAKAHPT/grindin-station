# frozen_string_literal: true

require "net/http"

module Commanders
  # The bytes of a commander's art crop for the pictures Grindin draws (the Discord bot's result picture), fetched
  # from Scryfall's image host once and kept a week. Only https://cards.scryfall.io; nil when the art cannot be had
  # within TIMEOUT seconds, so a picture falls back to its plain background instead of failing.
  module ArtFile
    HOST = "cards.scryfall.io"
    TIMEOUT = 5
    MAX_BYTES = 3.megabytes
    HEADERS = { "User-Agent" => "GrindinStation/1.0", "Accept" => "image/*" }.freeze
    NETWORK_ERRORS = [Net::OpenTimeout, Net::ReadTimeout, Timeout::Error, SocketError, SystemCallError, EOFError,
                      Net::HTTPBadResponse, OpenSSL::SSL::SSLError].freeze

    def self.bytes(url)
      uri = scryfall_uri(url) or return
      key = "commander_art_file:#{Digest::SHA256.hexdigest(uri.to_s)}"
      Rails.cache.fetch(key, expires_in: 7.days, skip_nil: true) { fetch(uri) }
    end

    def self.scryfall_uri(url)
      uri = URI.parse(url.to_s)
      uri if uri.is_a?(URI::HTTPS) && uri.host == HOST
    rescue URI::InvalidURIError
      nil
    end

    def self.fetch(uri)
      response =
        Net::HTTP.start(uri.host, 443, use_ssl: true, open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
          http.get(uri.request_uri, HEADERS)
        end
      body = response.body.to_s
      body if response.is_a?(Net::HTTPSuccess) && body.bytesize.between?(1, MAX_BYTES)
    rescue *NETWORK_ERRORS => e
      Rails.logger.warn("Commander art not fetched (#{e.class.name})")
      nil
    end

    private_class_method :scryfall_uri, :fetch
  end
end
