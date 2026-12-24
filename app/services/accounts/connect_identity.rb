# frozen_string_literal: true

module Accounts
  # Finds or links the user behind an OmniAuth sign-in. A known identity signs its owner in; a signed-in
  # user links the identity to themselves; otherwise a provider-verified e-mail links to the account that
  # uses it, or creates a new user with a random password. An account whose e-mail was never confirmed
  # may have been opened by someone else with that address, so linking confirms it and voids its password.
  class ConnectIdentity
    # The provider has not verified the e-mail, so it cannot create or link an account.
    class UnverifiedEmail < StandardError; end
    # A signed-in user tried to link an identity that belongs to another user.
    class IdentityTaken < StandardError; end

    # Where each provider says it verified the e-mail (raw_info from the strategy).
    VERIFIED_KEYS = { "google_oauth2" => "email_verified", "discord" => "verified" }.freeze

    def self.call(auth:, current_user: nil)
      identity = Identity.find_by(provider: auth.provider, uid: auth.uid.to_s)
      return claimed(identity, current_user, auth) if identity
      return link(current_user, auth) if current_user

      raise UnverifiedEmail unless email_verified?(auth)

      User.transaction { link(existing_owner(auth.info.email) || create_user(auth.info), auth) }
    end

    # The account that already uses the verified e-mail; if never confirmed, the e-mail owner takes it over.
    def self.existing_owner(email)
      user = email.present? && User.find_by(email_address: email)
      return unless user
      return user if user.confirmed?

      user.update!(password: SecureRandom.base58(32), password_set: false, confirmed_at: Time.current)
      user
    end

    # Each sign-in brings the provider's current name: an event showing Discord names reads it (PlayerNames).
    def self.claimed(identity, current_user, auth)
      raise IdentityTaken if current_user && identity.user_id != current_user.id

      name = auth.info.name.to_s.strip
      identity.update!(name: name, name_checked_at: Time.current) if name.present?
      identity.user
    end

    def self.email_verified?(auth)
      raw = auth.dig("extra", "raw_info") || {}
      key = VERIFIED_KEYS[auth.provider]
      return raw[key] == true if key && raw.key?(key)

      auth.info.email_verified == true
    end

    def self.create_user(info)
      name = info.name.presence || info.email.to_s.split("@").first
      User.create!(email_address: info.email, name: name.first(User::NAME_MAX), password: SecureRandom.base58(32),
                   password_set: false)
    end

    def self.link(user, auth)
      identity = user.identities.create!(provider: auth.provider, uid: auth.uid.to_s, email: auth.info.email,
                                         name: auth.info.name, name_checked_at: Time.current)
      Audit.record(:identity_linked, actor: user, subject: identity, provider: auth.provider)
      user
    end
    private_class_method :claimed, :existing_owner, :email_verified?, :create_user, :link
  end
end
