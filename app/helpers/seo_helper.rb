# frozen_string_literal: true

# What search engines need to tell the languages apart and to know a page's own address. The three languages share
# one address and the visitor's choice lives in a cookie, so a crawler (no cookies) would only ever see English;
# ?locale=pt / ?locale=es serve the other languages, and every page lists all three (hreflang) and names its own
# version as canonical. Only the query parameters that change the content are kept (filters and sorting are not).
module SeoHelper
  CONTENT_PARAMS = %w[page tab round filter].freeze

  def seo_links
    links = I18n.available_locales.map { |locale| alternate_link(locale, locale) }
    links << alternate_link("x-default", I18n.default_locale)
    links << tag.link(rel: "canonical", href: localized_url(I18n.locale))
    safe_join(links, "\n")
  end

  private

  def alternate_link(hreflang, locale) = tag.link(rel: "alternate", hreflang: hreflang, href: localized_url(locale))

  def localized_url(locale)
    query = request.query_parameters.slice(*CONTENT_PARAMS)
    query["locale"] = locale.to_s unless locale.to_sym == I18n.default_locale
    page = "#{request.base_url}#{request.path}"
    query.empty? ? page : "#{page}?#{query.to_query}"
  end
end
