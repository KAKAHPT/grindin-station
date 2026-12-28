# frozen_string_literal: true

# A web address as people type it, put right (owner, 2026-12-28): "instagram.com/shop" is https://instagram.com/shop.
# Anything that does not look like one stays as it was, for the model to refuse.
module WebAddress
  extend self

  BARE = %r{\A[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(:\d+)?([/?#]\S*)?\z}i

  def tidy(text)
    text = text.to_s.strip
    BARE.match?(text) ? "https://#{text}" : text.presence
  end

  # A Discord invite: "Discord.gg/abc", "http://www.discord.gg/abc/" and https://discord.gg/abc are the same.
  def discord(text)
    tidy(text)&.sub(%r{\Ahttps?://(?:www\.)?(discord\.[a-z]+(?:/invite)?)(?=/)}i) { "https://#{Regexp.last_match(1).downcase}" }
      &.delete_suffix("/")
  end
end
