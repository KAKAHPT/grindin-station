# frozen_string_literal: true

# Convoke (convoke.games) makes the online game of a full league table through its partner API. The key comes only
# from ENV (CONVOKE_API_KEY) and goes only into the request's x-api-key header.
module Convoke
  # Discord ids and names of the players go to Convoke; Convoke sends nothing back but the game's link.
  class Unavailable < StandardError; end

  def self.api_key = ENV["CONVOKE_API_KEY"].to_s.strip

  def self.configured? = !api_key.empty?

  # A link a player can follow: https only, 300 characters at most (also for a pasted /link).
  def self.link?(url) = url.is_a?(String) && url.length <= 300 && url.match?(%r{\Ahttps://[^\s<>"]+\z})
end
