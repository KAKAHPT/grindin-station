# frozen_string_literal: true

# The test site (staging.grindin.cedhpt.com): the same image as the real site, with GS_STAGING=1 in its container.
# The switch puts an entry password in front of everything (Staging::Gate), turns every module on (Features), shows
# the "test site" strip, confirms sign-ups at once (staging sends no mail) and allows db:seed. Unset, nothing changes.
# Loaded once at boot (config/initializers/staging.rb), outside the autoloader: the middleware stack holds it.
module Staging
  # The one shared name the testers type; the password is the secret.
  USER = "grindin"
  MIN_PASSWORD_LENGTH = 12
  STREAM_ENTRY = "entry_token"

  def self.on? = ENV["GS_STAGING"] == "1"

  def self.password = ENV["STAGING_PASSWORD"].to_s

  # The keyed hash that stands in for the password; a new password voids every one of them.
  def self.key_for(what) = OpenSSL::HMAC.hexdigest("SHA256", password, "grindin-staging-#{what}")

  # An address OBS opens by itself, where nobody can type the password: on the test site it carries an entry that
  # opens the Stream Kit's pages and nothing else (Staging::Gate::STREAM). "token" in the name keeps it out of the log.
  def self.stream_address(url) = on? ? "#{url}?#{STREAM_ENTRY}=#{key_for('stream')}" : url
end
