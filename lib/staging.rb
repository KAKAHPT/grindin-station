# frozen_string_literal: true

# The test site (staging.grindin.cedhpt.com): the same image as the real site, with GS_STAGING=1 in its container.
# The switch puts an entry password in front of everything (Staging::Gate), turns every module on (Features), shows
# the "test site" strip, confirms sign-ups at once (staging sends no mail) and allows db:seed. Unset, nothing changes.
# Loaded once at boot (config/initializers/staging.rb), outside the autoloader: the middleware stack holds it.
module Staging
  # The one shared name the testers type; the password is the secret.
  USER = "grindin"
  MIN_PASSWORD_LENGTH = 12

  def self.on? = ENV["GS_STAGING"] == "1"

  def self.password = ENV["STAGING_PASSWORD"].to_s
end
