# frozen_string_literal: true

require "test_helper"

# What search engines read: robots.txt points at the sitemap, and the sitemap lists the public pages only.
class SearchEnginesTest < ActionDispatch::IntegrationTest
  teardown { Features.settings = nil }

  test "robots.txt lets crawlers in, keeps them off private areas and points at the sitemap" do
    get "/robots.txt"

    assert_response :success
    assert_includes response.body, "User-agent: *"
    assert_includes response.body, "Disallow: /organizer"
    assert_includes response.body, "Sitemap: http://www.example.com/sitemap.xml"
    assert_not_includes response.body, "Disallow: /\n"
  end

  test "the sitemap lists public events, organizers and profiles, never drafts or hidden profiles" do
    users(:player_one).update!(visibility: "private")
    events(:standard_tournament).event_organizer.update!(suspended_at: nil)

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

  test "paused modules stay out of the sitemap" do
    Features.settings = Features::NAMES.index_with(true).merge(leagues: false, rankings: false)

    get "/sitemap.xml"

    assert_not_includes response.body, "/rankings"
    assert_not_includes response.body, "/leagues"
    assert_includes response.body, "/circuits"
  end
end
