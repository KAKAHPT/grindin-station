# frozen_string_literal: true

# A page opened on an old address of the site moves to the same page on GS_DOMAIN (lib/old_host_redirect.rb;
# owner, 2026-12-22: grindinstation.gg). It must run first, before the test site's password (Staging::Gate,
# config/initializers/staging.rb, which runs earlier by name), so a visitor types the password once, on the new
# address. With GS_REDIRECT_FROM or GS_DOMAIN unset (development, test, the image build) it passes everything on.
require "old_host_redirect"

Rails.application.config.middleware.insert_before 0, OldHostRedirect,
                                                  from: ENV.fetch("GS_REDIRECT_FROM", ""),
                                                  to: ENV.fetch("GS_DOMAIN", "")
