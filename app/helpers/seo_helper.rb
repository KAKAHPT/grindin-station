# frozen_string_literal: true

# What search engines need to tell the languages apart and to know a page's own address. The three languages share
# one address and the visitor's choice lives in a cookie, so a crawler (no cookies) would only ever see English;
# ?locale=pt / ?locale=es serve the other languages, and every page lists all three (hreflang) and names its own
# version as canonical. Only the query parameters that change the content are kept (filters and sorting are not). A page
# reached at another address than its own (a league at its code) names its own with content_for :canonical_path; each
# format's leaderboard is a page of its own (content_for :canonical_play).
module SeoHelper
  CURRENCY_CODES = { "euro" => "EUR", "dollar" => "USD", "real" => "BRL" }.freeze
  CONTENT_PARAMS = %w[page tab round filter].freeze

  def seo_links
    links = I18n.available_locales.map { |locale| alternate_link(locale, locale) }
    links << alternate_link("x-default", I18n.default_locale)
    links << tag.link(rel: "canonical", href: localized_url(I18n.locale))
    safe_join(links, "\n")
  end

  # schema.org Event for a tournament or league page, so search engines can list it as an event (name, dates, place,
  # organizer, price). Nothing while the date is to be announced: an event without its start date is not listed.
  # Nothing for an unlisted event either, whose pages also ask search engines not to list them (unlisted_robots_tag),
  # nor in the preview of one not created yet.
  def event_structured_data(event)
    return if event.new_record? || event.date_tba || event.start_time.nil? || event.off_lists?

    json_ld(event_data(event).compact)
  end

  # For a page only a link opens.
  def no_index_tag = tag.meta(name: "robots", content: "noindex")

  # An unlisted event's pages (2026-12-17): anyone with the link opens them, search engines do not list them.
  def unlisted_robots_tag(event)
    no_index_tag if event&.off_lists?
  end

  # Grindin Station's own Discord server (2026-12-23), an invite that never expires: the footer, llms.txt, the
  # landing's data and, written out, the error pages in public/. The one below is cEDH PT's.
  DISCORD = "https://discord.gg/njduxCy4UY"

  # cEDH PT, who makes Grindin Station: its site and accounts, so search engines and AI answers tie the product to it.
  PUBLISHER = { "@type" => "Organization", "@id" => "https://cedhpt.com/#organization", "name" => "cEDH PT",
                "alternateName" => "cEDH Portugal", "url" => "https://cedhpt.com", "email" => "info@cedhpt.com",
                "areaServed" => "PT",
                "sameAs" => %w[https://www.instagram.com/cedhpt https://www.youtube.com/cedhpt
                               https://www.facebook.com/cedhpt https://x.com/cedhpt https://www.patreon.com/cedhpt
                               https://discord.gg/Vb3GTrHPsW] }.freeze
  # The other names people type for the site (2026-12-21): "Grinding Station" is also a Magic card, so the
  # product's own name is tied to it here and the search engines can tell the two apart.
  ALTERNATE_NAMES = ["Grindin", "Grinding Station"].freeze
  FEATURES = ["Swiss pairings with no rematches", "Seat 1-4 balanced by each player's seat history",
              "Live pairings, tables and round clock on every phone", "Judge Center",
              "Final standings with commanders and metagame", "Leagues and points circuits"].freeze

  # The landing: who makes the site (cEDH PT), the site, and the software itself (free web app for cEDH events).
  def home_structured_data
    app_id = "#{root_url}#app"
    website = { "@type" => "WebSite", "@id" => "#{root_url}#website", "name" => t("app.name"),
                "alternateName" => ALTERNATE_NAMES, "url" => root_url, "description" => t("app.description"),
                "inLanguage" => I18n.available_locales.map(&:to_s), "publisher" => { "@id" => PUBLISHER["@id"] },
                "about" => { "@id" => app_id } }
    json_ld({ "@context" => "https://schema.org", "@graph" => [PUBLISHER, website, home_app_data(app_id)] })
  end

  private

  def json_ld(data)
    tag.script(data.to_json.html_safe, type: "application/ld+json", nonce: content_security_policy_nonce) # rubocop:disable Rails/OutputSafety
  end

  def home_app_data(app_id)
    { "@type" => "WebApplication", "@id" => app_id, "name" => t("app.name"), "alternateName" => ALTERNATE_NAMES,
      "url" => root_url, "sameAs" => [DISCORD], "description" => t("landing.description_cedh"),
      "applicationCategory" => "SportsApplication", "applicationSubCategory" => "Tournament management software",
      "operatingSystem" => "Any (web browser)", "inLanguage" => I18n.available_locales.map(&:to_s),
      "image" => site_picture_url, "featureList" => FEATURES,
      "offers" => { "@type" => "Offer", "price" => "0", "priceCurrency" => "EUR" },
      "publisher" => { "@id" => PUBLISHER["@id"] },
      "about" => { "@type" => "Game", "name" => "Magic: The Gathering Commander (cEDH)" } }
  end

  def event_data(event)
    { "@context" => "https://schema.org", "@type" => "Event", "name" => event.name,
      "url" => play_event_url(event.slug), "startDate" => event.start_time.iso8601,
      "endDate" => event.end_time&.iso8601, "eventStatus" => event_status(event),
      "eventAttendanceMode" => "https://schema.org/OfflineEventAttendanceMode",
      "description" => event_description(event),
      "image" => event_image_url(event), "location" => event_location(event),
      "organizer" => event_organizer_data(event), "offers" => event_offer(event) }
  end

  def event_description(event)
    event.description.to_s.squish.truncate(300).presence || t("play.description", event: event.name)
  end

  def event_status(event)
    status = event.canceled? ? "EventCancelled" : "EventScheduled"
    "https://schema.org/#{status}"
  end

  def event_image_url(event)
    event.cover.attached? ? rails_storage_proxy_url(event.cover) : site_picture_url
  end

  def event_location(event)
    return if event.address.blank?

    { "@type" => "Place", "name" => event.address.to_s.split(",").first.strip,
      "address" => { "@type" => "PostalAddress", "streetAddress" => event.address.to_s.squish,
                     "addressCountry" => event.country }.compact }
  end

  def event_organizer_data(event)
    organizer = event.event_organizer
    return unless organizer

    handle = organizer.user&.handle
    url = organizer_profile_url(handle) if handle && Features.on?(:organizers)
    { "@type" => "Organization", "name" => organizer.name, "url" => url }.compact
  end

  def event_offer(event)
    return if event.price.nil? || event.payment_on_site

    { "@type" => "Offer", "price" => event.price.to_s, "priceCurrency" => CURRENCY_CODES.fetch(event.currency, "EUR"),
      "url" => play_event_url(event.slug), "availability" => "https://schema.org/#{event_availability(event)}",
      "validFrom" => (event.registration_opens_at || event.created_at).iso8601 }
  end

  # The three words Google knows: places to take now, registration that opens later, or no more places.
  def event_availability(event)
    return "PreOrder" if event.registration_waiting?

    event.accepts_registrations? && !event.sold_out? ? "InStock" : "SoldOut"
  end

  def canonical_page = "#{request.base_url}#{content_for(:canonical_path).presence || request.path}"

  def canonical_play = content_for(:canonical_play).presence&.to_s

  def alternate_link(hreflang, locale) = tag.link(rel: "alternate", hreflang: hreflang, href: localized_url(locale))

  def localized_url(locale)
    query = request.query_parameters.slice(*CONTENT_PARAMS)
    query["play"] = canonical_play if canonical_play
    query["locale"] = locale.to_s unless locale.to_sym == I18n.default_locale
    query.empty? ? canonical_page : "#{canonical_page}?#{query.to_query}"
  end
end
