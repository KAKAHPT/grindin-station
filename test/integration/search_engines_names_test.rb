# frozen_string_literal: true

require "test_helper"

# What AI assistants and answer engines read (owner, 2026-12-21): llms.txt, the landing's description of cEDH PT, the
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
  end

  private

  def played_finished(player)
    EventParticipant.new(event: events(:finished_tournament), player: players(player)).save!(validate: false)
  end
end
