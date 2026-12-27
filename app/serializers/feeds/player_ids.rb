# frozen_string_literal: true

module Feeds
  # What the list of tournaments calls a player: no name in it, and nothing on the site opens with it. The same in every
  # tournament for a public profile, whatever its name or @ become; anybody else (another visibility, a guest, a
  # removed account) has one of that tournament only, so this list does not put their events together (owner,
  # 2026-12-26). Made from players.key, which is random and changes when the account is removed.
  module PlayerIds
    def self.of(participant)
      user = participant.player.user
      source = user&.profile_visible_to?(nil) ? "player #{participant.player.key}" : "entry #{participant.id}"
      "p_#{OpenSSL::Digest::SHA256.hexdigest(source).first(20)}"
    end
  end
end
