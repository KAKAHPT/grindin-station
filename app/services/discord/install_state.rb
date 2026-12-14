# frozen_string_literal: true

module Discord
  # The `state` of Add to Discord: which league and which organizer started it, signed and good for 10 minutes, so
  # the callback can only finish what this site started for that person.
  module InstallState
    PURPOSE = "discord_install"
    LIFETIME = 10.minutes

    def self.sign(league:, user:)
      verifier.generate({ "league_id" => league.id, "user_id" => user.id }, purpose: PURPOSE, expires_in: LIFETIME)
    end

    # { league_id:, user_id: } or nil (forged, expired or not a state).
    def self.verify(token)
      data = verifier.verified(token.to_s, purpose: PURPOSE)
      data.is_a?(Hash) ? { league_id: data["league_id"], user_id: data["user_id"] } : nil
    rescue ActiveSupport::MessageVerifier::InvalidSignature, ArgumentError
      nil
    end

    def self.verifier = Rails.application.message_verifier(PURPOSE)
  end
end
