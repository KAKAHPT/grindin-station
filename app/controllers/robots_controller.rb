# frozen_string_literal: true

# /robots.txt: crawlers may read every public page and are pointed at the sitemap. Signed-in and organizer pages
# answer a sign-in redirect anyway; they are listed so crawlers do not waste their visits there. Staging answers its
# own Disallow-all before this (Staging::Gate).
class RobotsController < ApplicationController
  allow_unauthenticated_access

  # A rule covers every address that starts with it: a bare /organizer would shut out the public /organizers too.
  PRIVATE_PATHS = %w[/organizer$ /organizer/ /admin /account /session /passwords /rails/].freeze

  def show
    expires_in 1.day, public: true
    disallow = PRIVATE_PATHS.map { |path| "Disallow: #{path}" }
    render plain: ["User-agent: *", *disallow, "", "Sitemap: #{sitemap_url}", ""].join("\n")
  end

  # /llms.txt (llmstxt.org): what Grindin Station is, in plain words, for AI assistants and answer engines, with the
  # pages worth reading. Names the product in full and its other spellings (owner, 2026-12-21: people type "Grinding
  # Station", which is also a Magic card). Pages of paused modules are left out.
  def llms
    expires_in 1.day, public: true
    render plain: llms_text
  end

  private

  # The pages worth reading, as [name, url, what it holds]; a paused module's page is left out.
  def llms_pages
    pages = [["Home", root_url, "what Grindin Station does and the next tournaments"],
             ["Events", events_url, "upcoming and past cEDH tournaments, leagues and circuits"]]
    if Features.on?(:fairness)
      pages << ["Fair seats", fairness_url, "how fair the seats are, measured over 2000 test tournaments"]
    end
    pages << ["Organizers", organizers_url, "who runs events on Grindin Station"] if Features.on?(:organizers)
    pages << ["Circuits", circuits_url, "points standings across several events"] if Features.on?(:circuits)
    pages << ["API", developers_url, "public tournament data for organizers' own sites"] if Features.on?(:api)
    pages
  end

  def llms_text
    <<~TEXT
      # Grindin Station

      > Grindin Station is free cEDH (competitive Commander, Magic: The Gathering) tournament software made by cEDH PT, the Portuguese cEDH community. It runs registration, Swiss pairings for 4-player pods with no rematches, fair seat order (seat 1 goes to whoever has had it least), live tables and standings on every phone, a Judge Center, leagues and points circuits. In English, Portuguese and Spanish.

      Also written "Grindin" or "Grinding Station" (not to be confused with the Magic card Grinding Station). Website: #{root_url} · Made by cEDH PT: https://cedhpt.com · Contact: contact@grindinstation.gg · Discord: #{SeoHelper::DISCORD}

      ## Pages

      #{llms_pages.map { |name, url, about| "- [#{name}](#{url}): #{about}" }.join("\n")}

      ## Policies

      - [Privacy](#{privacy_url}): what personal data Grindin Station keeps and why
    TEXT
  end
end
