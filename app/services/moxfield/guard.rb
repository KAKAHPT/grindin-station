# frozen_string_literal: true

module Moxfield
  # Owner, 2026-12-09: nobody may flood the site's one Moxfield queue on purpose. A player refused by a Moxfield limit
  # (adds and refreshes a minute, decks waiting, a deck refreshed again too soon) gets a strike; STRIKES within WINDOW
  # block their adds and refreshes for BLOCK, audited `moxfield_blocked`. Counted in Rails.cache (Solid Cache in
  # production, shared by every worker); each site counts its own players.
  module Guard
    STRIKES = 3
    WINDOW = 10.minutes
    BLOCK = 15.minutes

    extend self

    # When the player's block ends; nil when not blocked.
    def blocked_until(user)
      ends = Rails.cache.read(block_key(user)) or return nil
      ends = Time.zone.at(ends)
      ends if ends.future?
    end

    # Counts a refusal by a limit and answers its message, or the block's once this strike blocks.
    def refuse(user, message)
      (ends = strike!(user)) ? blocked_message(ends) : message
    end

    def blocked_message(ends) = I18n.t("decks.blocked", time: I18n.l(ends, format: "%H:%M"))

    # Counts one strike; answers the block's end when it blocks the player.
    def strike!(user)
      return if blocked_until(user)
      return if Rails.cache.increment(strikes_key(user), 1, expires_in: WINDOW).to_i < STRIKES

      ends = BLOCK.from_now
      Rails.cache.write(block_key(user), ends.to_i, expires_in: BLOCK)
      Rails.cache.delete(strikes_key(user))
      Audit.record("moxfield_blocked", actor: user, subject: user, until: ends.iso8601)
      ends
    end

    def strikes_key(user) = "moxfield:strikes:#{user.id}"
    def block_key(user) = "moxfield:blocked:#{user.id}"
  end
end
