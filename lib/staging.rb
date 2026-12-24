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

  # What stands in for the password in the 30-day pass cookie; a new password voids it.
  def self.pass = OpenSSL::HMAC.hexdigest("SHA256", password, "grindin-staging-pass")

  # What opens the Stream Kit's pages in OBS and nothing else (Staging::Gate::STREAM); a new password voids it too.
  # It is handed around in a file, so it is made with the server's own key: the password cannot be guessed from it.
  def self.stream_entry
    OpenSSL::HMAC.hexdigest("SHA256", Rails.application.secret_key_base, "grindin-staging-stream:#{password}")
  end

  # An address OBS opens by itself, where nobody can type the password: on the test site it carries the entry
  # ("token" in its name keeps it out of Rails' log).
  def self.stream_address(url) = on? ? "#{url}?#{STREAM_ENTRY}=#{stream_entry}" : url
end
