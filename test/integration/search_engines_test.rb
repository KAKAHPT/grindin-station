# frozen_string_literal: true

require "test_helper"

# What search engines read: robots.txt points at the sitemap, and the sitemap lists the public pages only.
class SearchEnginesTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per page
  teardown { Features.settings = nil }

  test "robots.txt lets crawlers in, keeps them off private areas and points at the sitemap" do
    get "/robots.txt"

    assert_response :success
    assert_includes response.body, "User-agent: *"
    # Whole paths: "Disallow: /organizer" also shut out the public /organizers.
    rules = response.body.lines(chomp: true).grep(/\ADisallow:/)
    assert_includes rules, "Disallow: /organizer/"
    assert_includes rules, "Disallow: /organizer$"
    assert_not_includes rules, "Disallow: /organizer"
    assert_includes response.body, "Sitemap: http://www.example.com/sitemap.xml"
    assert_not_includes response.body, "Disallow: /\n"
  end

  test "the sitemap lists public events, organizers and profiles, never drafts or hidden profiles" do
    users(:player_one).update!(visibility: "private")
    events(:standard_tournament).event_organizer.update!(suspended_at: nil)
    # A profile is listed once it has a finished event (2026-12-21).
    EventParticipant.new(event: events(:finished_tournament), player: players(:player_two)).save!(validate: false)

    get "/sitemap.xml"

    assert_response :success
    assert_equal "application/xml", response.media_type
    locs = Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
    assert_includes locs, "http://www.example.com/"
    assert_includes locs, "http://www.example.com/t/finished-tournament"
    assert_includes locs, "http://www.example.com/t/standard-tournament"
    assert_not_includes locs, "http://www.example.com/t/small-tournament" # draft
    assert_includes locs, "http://www.example.com/p/player-two"
    assert_not_includes locs, "http://www.example.com/p/player-one" # private
  end

  test "the sitemap lists a team once a public player who shows results finished a tournament, with teams on" do
    team = Team.create!(name: "Mesa Quatro", owner: users(:player_two))
    place = team.memberships.create!(user: users(:player_two), status: "accepted")
    address = "http://www.example.com/teams/mesa-quatro"
    assert_not_includes sitemap, address

    EventParticipant.new(event: events(:finished_tournament), player: players(:player_two)).save!(validate: false)
    assert_includes sitemap, address
    place.update_columns(status: "requested") # rubocop:disable Rails/SkipsModelValidations
    assert_not_includes sitemap, address
    place.update_columns(status: "accepted") # rubocop:disable Rails/SkipsModelValidations
    [{ show_results: false }, { visibility: "private" }].each do |hidden|
      users(:player_two).update!(show_results: true, visibility: "public", **hidden)
      assert_not_includes sitemap, address
    end
    users(:player_two).update!(visibility: "public")
    Features.settings = Features.settings.merge(teams: false)
    assert_not_includes sitemap, address
  end

  test "paused modules stay out of the sitemap" do
    Features.settings = Features::NAMES.index_with(true).merge(leagues: false, rankings: false)

    get "/sitemap.xml"

    assert_not_includes response.body, "/rankings"
    assert_not_includes response.body, "/leagues"
    assert_includes response.body, "/circuits"
  end

  test "every public page names its three languages and its own address" do
    get "/t/finished-tournament?round=2&q=ignored"

    assert_select "link[rel=alternate][hreflang=en][href=?]", "http://www.example.com/t/finished-tournament?round=2"
    assert_select "link[rel=alternate][hreflang=pt][href=?]",
                  "http://www.example.com/t/finished-tournament?locale=pt&round=2"
    assert_select "link[rel=alternate][hreflang=es][href=?]",
                  "http://www.example.com/t/finished-tournament?locale=es&round=2"
    assert_select "link[rel=alternate][hreflang=x-default][href=?]",
                  "http://www.example.com/t/finished-tournament?round=2"
    assert_select "link[rel=canonical][href=?]", "http://www.example.com/t/finished-tournament?round=2"
  end

  test "a crawler asking for Portuguese gets Portuguese, with its own canonical address" do
    get "/?locale=pt"

    assert_select "html[lang=pt]"
    assert_select "link[rel=canonical][href=?]", "http://www.example.com/?locale=pt"
  end

  test "a tournament page describes itself as an event for search engines, safely escaped" do
    event = events(:finished_tournament)
    event.update_columns(name: "Cup </script><b>", address: "Loja X, Rua A 1, Lisboa", country: "PT", price: 10, # rubocop:disable Rails/SkipsModelValidations
                         currency: 0, date_tba: false)

    get "/t/#{event.slug}"

    script = css_select("script[type='application/ld+json']").sole
    assert_not_includes script.to_html, "</script><b>"
    data = JSON.parse(script.text)
    assert_equal ["Event", "Cup </script><b>"], data.values_at("@type", "name")
    assert_equal event.start_time.iso8601, data["startDate"]
    assert_equal "Loja X", data.dig("location", "name")
    assert_equal "PT", data.dig("location", "address", "addressCountry")
    assert_equal %w[10.0 EUR], data["offers"].values_at("price", "priceCurrency")

    event.update_columns(payment_on_site: true) # rubocop:disable Rails/SkipsModelValidations
    get "/t/#{event.slug}"

    assert_not JSON.parse(css_select("script[type='application/ld+json']").sole.text).key?("offers")
  end

  test "an event whose date is to be announced is not described as an event" do
    event = events(:finished_tournament)
    event.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations

    get "/t/#{event.slug}"

    assert_select "script[type='application/ld+json']", count: 0
  end

  test "list and home pages carry their own title and description" do
    get "/events"
    assert_select "title", text: "#{I18n.t('seo.events_title')} · Grindin Station"
    assert_select "meta[name=description][content=?]", I18n.t("seo.events_description")

    get "/"
    assert_select "title", text: "Grindin Station · #{I18n.t('seo.home_title')}"
    assert_select "script[type='application/ld+json']", text: /WebSite/
  end

  private

  def sitemap
    get "/sitemap.xml"
    Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
  end
end
