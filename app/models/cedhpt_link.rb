# frozen_string_literal: true

# The link between a Grindin Station account and a cedhpt.com player profile (owner, 2026-12-11).
#
# 1. cedhpt.com sends the signed-in player to /link/cedhpt with a random nonce (64 hex characters).
# 2. The player, signed in here, confirms: confirm! keeps the nonce's digest (any older link of theirs goes).
# 3. cedhpt.com's server claims the nonce within CLAIM_WITHIN: claim! gives it a token once and forgets the nonce.
# 4. cedhpt.com reads the player's results with that token (Api::V1::CedhptLinksController) until either side
#    unlinks. Only SHA-256 digests of the nonce and the token are stored.
class CedhptLink < ApplicationRecord
  SECRET = /\A[0-9a-f]{64}\z/
  CLAIM_WITHIN = 10.minutes
  NAME_MAX = 100

  belongs_to :user

  validates :cedhpt_name, length: { maximum: NAME_MAX }
  validates :confirmed_at, presence: true

  def self.digest(value) = OpenSSL::Digest::SHA256.hexdigest(value.to_s)

  def self.secret?(value) = value.is_a?(String) && value.match?(SECRET)

  # The player said yes: a new waiting link for this nonce, replacing any link the account had.
  def self.confirm!(user:, nonce:, name:)
    raise ArgumentError, "bad nonce" unless secret?(nonce)

    transaction do
      where(user: user).delete_all
      create!(user: user, nonce_digest: digest(nonce), cedhpt_name: name.to_s.squish.first(NAME_MAX).presence,
              confirmed_at: Time.current)
    end
  end

  # cedhpt.com's server turns a fresh nonce into a token, once. @return [[CedhptLink, String], nil]
  def self.claim!(nonce)
    return unless secret?(nonce)

    transaction do
      link = lock.find_by(nonce_digest: digest(nonce), claimed_at: nil)
      next unless link && link.confirmed_at > CLAIM_WITHIN.ago

      token = SecureRandom.hex(32)
      link.update!(nonce_digest: nil, token_digest: digest(token), claimed_at: Time.current)
      [link, token]
    end
  end

  def self.for_token(token)
    find_by(token_digest: digest(token)) if secret?(token)
  end

  def claimed? = claimed_at.present?
end
