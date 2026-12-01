# frozen_string_literal: true

# /robots.txt: crawlers may read every public page and are pointed at the sitemap. Signed-in and organizer pages
# answer a sign-in redirect anyway; they are listed so crawlers do not waste their visits there. Staging answers its
# own Disallow-all before this (Staging::Gate).
class RobotsController < ApplicationController
  allow_unauthenticated_access

  PRIVATE_PATHS = %w[/organizer /admin /account /session /passwords /rails/].freeze

  def show
    expires_in 1.day, public: true
    disallow = PRIVATE_PATHS.map { |path| "Disallow: #{path}" }
    render plain: ["User-agent: *", *disallow, "", "Sitemap: #{sitemap_url}", ""].join("\n")
  end
end
