# frozen_string_literal: true

require "test_helper"

# What AI assistants and answer engines read (2026-12-21): llms.txt, the landing's description of cEDH PT, the
# site and the software with the names people type ("Grinding Station"), the card of a pasted link on the list pages,
# and empty player profiles kept out of search engines.
class SearchEnginesNamesTest < ActionDispatch::IntegrationTest
  test "the sitemap leaves out profiles without a finished event, and their pages ask not to be listed" do
    played_finished(:player_two)

    get "/sitemap.xml"

    locs = Nokogiri::XML(response.body).remove_namespaces!.xpath("//loc").map(&:text)
    assert_includes locs, "http://www.example.com/p/player-two"
    assert_not_includes locs, "http://www.example.com/p/player-three"

    get "/p/player-three"
    assert_select "meta[name=robots][content=?]", "noindex, follow"
    get "/p/player-two"
    assert_select "meta[name=robots]", count: 0
  end

  test "a judge whose main profile is the judge's is listed as any other, unless there is nothing to show" do
    main = { judge_since: 1.year.ago, judge_kind: "community", judge_public: true, judge_first: true }
    played_finished(:player_two)
    users(:player_two).update!(main)
    users(:player_three).update!(main)

    get "/p/player-two"
    assert_select "[data-judge-figures]"
    assert_select "meta[name=robots]", count: 0
    get "/p/player-three"
    assert_select "meta[name=robots][content=?]", "noindex, follow"

    users(:player_two).update!(show_results: false)
    get "/p/player-two"
    assert_select "meta[name=robots][content=?]", "noindex, follow"
    judged = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :finished)
    EventStaff.create!(event: judged, user: users(:player_two), role: "judge")
    get "/p/player-two"
    assert_select "meta[name=robots]", count: 0

    users(:player_two).update!(judge_first: false)
    get "/p/player-two?view=judge"
    assert_select "meta[name=robots][content=?]", "noindex, follow"
  end

  test "a title with an ampersand is escaped once in the title and the share card" do
    circuit = Circuit.first
    circuit.update_columns(name: "Cup & Co") # rubocop:disable Rails/SkipsModelValidations

    get "/circuits/#{circuit.id}"

    assert_select "title", text: /\ACup & Co/
    assert_select "meta[property='og:title'][content^=?]", "Cup & Co"
    assert_not_includes response.body, "&amp;amp;"
  end

  test "llms.txt names the product in full, its other spellings and its main pages" do
    get "/llms.txt"

    assert_response :success
    assert_equal "text/plain", response.media_type
    assert response.body.start_with?("# Grindin Station\n")
    assert_includes response.body, "Grinding Station"
    assert_includes response.body, "cEDH PT"
    assert_includes response.body, "(http://www.example.com/fairness)"
    assert_includes response.body, "(http://www.example.com/privacy)"
    assert_includes response.body, "Discord: #{SeoHelper::DISCORD}"
  end

  # The site's own Discord server; cEDH PT's stays only in cEDH PT's own data.
  test "the footer's two Discord links open Grindin Station's server" do
    ["/", "/events", "/session/new"].each do |page|
      get page
      hrefs = css_select("footer[data-site-footer] a[href*='discord.gg']").pluck("href")
      assert_equal [SeoHelper::DISCORD] * 2, hrefs, page
    end
  end

  test "every error page says where to ask for help, on the same server" do
    pages = Rails.public_path.glob("*.html").reject { |file| file.basename.to_s.start_with?("zz-") }
    assert_equal 5, pages.size
    pages.each { |file| assert_includes file.read, "<a href=\"#{SeoHelper::DISCORD}\">", file.basename.to_s }
  end

  test "list pages carry the card a pasted link turns into" do
    get "/events"

    assert_select "meta[property='og:title'][content=?]", "#{I18n.t('seo.events_title')} · Grindin Station"
    assert_select "meta[property='og:description'][content=?]", I18n.t("seo.events_description")
    assert_select "meta[name='twitter:card']"
  end

  test "the landing describes cEDH PT, the site and the software, with the names people type" do
    get "/"

    graph = JSON.parse(css_select("script[type='application/ld+json']").sole.text)["@graph"]
    types = graph.index_by { |node| node["@type"] }
    assert_equal %w[Organization WebSite WebApplication], graph.pluck("@type")
    assert_equal "cEDH PT", types["Organization"]["name"]
    assert_includes types["WebApplication"]["alternateName"], "Grinding Station"
    assert_equal "0", types["WebApplication"].dig("offers", "price")
    assert_equal types["Organization"]["@id"], types["WebSite"].dig("publisher", "@id")
    assert_equal [SeoHelper::DISCORD], types["WebApplication"]["sameAs"]
  end

  private

  def played_finished(player)
    EventParticipant.new(event: events(:finished_tournament), player: players(player)).save!(validate: false)
  end
end
