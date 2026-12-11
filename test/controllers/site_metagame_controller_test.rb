# frozen_string_literal: true

require "test_helper"

# /metagame (owner, 2026-12-11): the site's metagame, from every finished cEDH tournament; a module.
class SiteMetagameControllerTest < ActionDispatch::IntegrationTest
  include MetagameWorld

  KRAUM = "Kraum, Ludevic's Opus / Tymna the Weaver"
  KINNAN = "Kinnan, Bonder Prodigy"

  setup do
    clear_finished_tournaments
    names = [KRAUM, KRAUM, KINNAN, "Tivit, Seller of Secrets", "Sisay, Weatherlight Captain",
             "Najeela, the Blade-Blossom", "Magda, Brazen Outlaw", "Kenrith, the Returned King"]
    @lisbon = finished_tournament(at: 1.month.ago, country: "PT", name: "Lisbon Cup", commanders: names)
    @madrid = finished_tournament(at: 2.months.ago, country: "ES", name: "Madrid Clash",
                                  commanders: [KINNAN] + ([nil] * 7))
    deck = { "name" => "Deck", "cards" => [{ "name" => "Sol Ring" }] }
    @lisbon.event_participants.first.update_columns(deck_snapshot: deck) # rubocop:disable Rails/SkipsModelValidations
    CommanderArt.create!(name_key: CommanderArt.key_for(KINNAN), card_names: [KINNAN], artists: ["A"],
                         art_urls: ["https://img/kinnan.jpg"], looked_up_at: Time.current, colors: %w[U G])
  end

  teardown { Features.settings = nil }

  test "the page: banner, filters, podium, boxes, champions, colours and cards" do
    get metagame_path

    assert_response :success
    assert_select "header[data-list-header] h1", text: "Metagame"
    assert_select "header a.on[href=?]", metagame_path
    assert_select "form[data-filter-bar] .seg a", text: "All time"
    assert_select "form[data-filter-bar] select[name=country] option[value=PT]"
    assert_select "[data-meta-totals] [data-total=events] b", text: "2"
    assert_select "[data-meta-podium] [data-podium-place]", 3
    assert_select "[data-podium-place='1'] [data-meta-name]", text: KINNAN
    assert_select "[data-podium-place='1'] img[alt='{U}']"
    assert_select "[data-podium-place='1'] img[src='https://img/kinnan.jpg']"
    assert_select "[data-meta-box]", 4
    # Madrid's winner registered no commander: not a metagame champion.
    assert_select "[data-meta-champion]", 1
    assert_select "[data-meta-champion] a[href=?]", play_metagame_path(@lisbon.slug)
    assert_select "[data-meta-colour]", 1
    assert_select "[data-meta-card]", text: /Sol Ring/
    assert_select "[data-meta-all] tbody tr", 7
  end

  test "the filters narrow the page and unknown values are ignored" do
    get metagame_path(country: "ES", period: "all", size: "nope")

    assert_response :success
    assert_select "[data-meta-totals] [data-total=events] b", text: "1"
    assert_select "[data-meta-podium] [data-podium-place]", 1
    assert_select "[data-meta-box]", 0
    assert_select "select[name=country] option[selected][value=ES]"
  end

  test "nothing finished yet: the page says so" do
    Tournament.where(id: [@lisbon.id, @madrid.id]).update_all(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations

    get metagame_path

    assert_response :success
    assert_select "[data-meta-empty]"
    assert_select "[data-meta-podium]", 0
  end

  test "no finished tournament of 100 players: the filters stay and the page says so" do
    get metagame_path(size: 100)

    assert_response :success
    assert_select "[data-meta-empty]"
    assert_select "form[data-filter-bar] select[name=size]"
  end

  test "module off: the address is not found and the top bar has no link" do
    Features.settings = Features.launch

    get "/metagame"
    assert_response :not_found

    get events_path
    assert_select "a[href=?]", "/metagame", count: 0
  end

  test "module on: the top bar links to it and the sitemap lists it" do
    get events_path
    assert_select "header nav a[href=?]", metagame_path, text: "Metagame"

    get "/sitemap.xml"
    assert_includes response.body, metagame_url
  end

  test "the page reads in Portuguese and Spanish too" do
    %w[pt es].each do |locale|
      get metagame_path(locale: locale)
      assert_response :success
      assert_no_match(/translation missing/i, response.body)
    end
  end
end
