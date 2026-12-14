# frozen_string_literal: true

module Discord
  # Discord signs each interaction with the application's Ed25519 key over timestamp + body. A request whose
  # signature does not verify with DISCORD_PUBLIC_KEY, or whose timestamp is more than MAX_AGE away, is refused.
  module Signature
    MAX_AGE = 5.minutes

    def self.valid?(body:, timestamp:, signature:, now: Time.current)
      return false unless timestamp.to_s.match?(/\A\d{1,12}\z/) && signature.to_s.match?(/\A\h{128}\z/)
      return false if (now.to_i - timestamp.to_i).abs > MAX_AGE

      key.verify(nil, [signature].pack("H*"), timestamp + body.to_s)
    rescue OpenSSL::PKey::PKeyError, ArgumentError
      false
    end

    def self.key = OpenSSL::PKey.new_raw_public_key("ED25519", [Discord.public_key].pack("H*"))
  end
end
