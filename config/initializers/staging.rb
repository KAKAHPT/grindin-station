# frozen_string_literal: true

require Rails.root.join("lib/staging").to_s
require Rails.root.join("lib/staging/gate").to_s

# First in the stack, so even assets and uploads of the test site need the password (see lib/staging.rb).
Rails.application.config.middleware.insert_before 0, Staging::Gate

if Staging.on? && Staging.password.length < Staging::MIN_PASSWORD_LENGTH
  raise "GS_STAGING=1 needs STAGING_PASSWORD (#{Staging::MIN_PASSWORD_LENGTH}+ characters)"
end
