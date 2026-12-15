# frozen_string_literal: true

# A test Discord application: an Ed25519 key pair standing in for Discord's, so tests can sign interactions the
# way Discord does (signature over timestamp + body) and post them to /discord/interactions.
module DiscordSigning
  KEY = OpenSSL::PKey.generate_key("ED25519")
  PUBLIC_HEX = KEY.raw_public_key.unpack1("H*")
  ENV_VALUES = { "DISCORD_PUBLIC_KEY" => PUBLIC_HEX, "DISCORD_BOT_TOKEN" => "test-bot-token",
                 "DISCORD_APPLICATION_ID" => "100000000000000001" }.freeze

  def with_discord(&block)
    with_env(ENV_VALUES, &block)
  end

  def discord_headers(body, timestamp: Time.current.to_i.to_s, key: KEY)
    { "X-Signature-Ed25519" => key.sign(nil, timestamp + body).unpack1("H*"),
      "X-Signature-Timestamp" => timestamp, "Content-Type" => "application/json" }
  end

  def post_interaction(payload, **)
    body = payload.to_json
    post discord_interactions_path, params: body, headers: discord_headers(body, **)
  end
end
