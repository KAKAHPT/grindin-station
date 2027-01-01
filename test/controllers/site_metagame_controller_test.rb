# frozen_string_literal: true

require "test_helper"

# /metagame: the site's metagame, from every finished cEDH tournament, as plain lists; a module.
class SiteMetagameControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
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
                         art_urls: ["https://img/kinnan.jpg"], looked_up_at: Time.current)
  end

  teardown { Features.settings = nil }

  test "the page: name and format, figures, tabs, search and the commanders' list" do
    get metagame_path(period: "all")

    assert_response :success
    assert_select "h1", text: "Metagame cEDH"
    assert_select "header a.on[href=?]", metagame_path
    assert_equal(%w[2 9 7 1], css_select("[data-rankings-figures] dd").map(&:text))
    assert_select "[data-meta-line]", text: "9 decks in 2 tournaments."
    assert_equal(%w[commanders winners cards], css_select("[data-meta-tabs] a").pluck("data-meta-tab"))
    assert_select "[data-meta-tabs] a[aria-current=page][data-meta-tab=commanders]"
    assert_select "form[data-filter-bar][data-filter-fold] select[name=country] option[value=PT]"
    assert_select "[data-meta-commander]", 7
    assert_select "[data-meta-commander]:first-child" do
      assert_select "[data-meta-name]", text: KINNAN
      assert_select "img[src='https://img/kinnan.jpg']"
      assert_select "[data-decks]", text: "2"
      assert_select "[data-share]", text: "22.2%"
      assert_select "[data-record]", text: /\A\d+-\d+-\d+\z/
      assert_select "[data-win]", text: /%\z/
    end
    assert_select "[data-meta-all]", 0
  end

  test "partners: both pictures, and the short name for a phone" do
    get metagame_path

    row = css_select("[data-meta-commander]").find { |line| line.text.include?("Tymna") }
    assert_equal 2, row.css("img").size
    assert_equal "Kraum / Tymna", row.at_css(".mm-short").text
  end

  test "two commanders with one short name keep their whole names on a phone" do
    names = ["Atraxa, Grand Unifier", "Atraxa, Praetors' Voice"]
    finished_tournament(at: 1.week.ago, country: "PT", name: "Porto Cup", commanders: names + ([KINNAN] * 6))
    get metagame_path(period: "all")

    short = css_select("[data-meta-commander] .mm-short").map(&:text)
    assert_empty names - short
    assert_includes short, "Kinnan"
  end

  test "an empty tab gives the real reason" do
    @lisbon.event_participants.update_all(commander: nil, deck_snapshot: nil) # rubocop:disable Rails/SkipsModelValidations
    { "commanders" => "no_commanders", "winners" => "no_winners", "cards" => "no_lists" }.each do |tab, text|
      get metagame_path(country: "PT", period: "all", tab: tab)
      assert_select "[data-meta-empty]", text: I18n.t("site_metagame.#{text}")
    end
  end

  test "the winners, the newest first, each leading to its tournament's Metagame" do
    get metagame_path(tab: "winners")

    assert_select "[data-meta-winner]", 2
    assert_select "[data-meta-winner]:first-child a[href=?]", play_metagame_path(@lisbon.slug), text: /Kraum/
    assert_select "[data-meta-winner]:first-child", text: /Lisbon Cup/
    assert_select "[data-meta-winner]:first-child [data-players]", text: "8"
    assert_match(/Kraum.*, Lisbon Cup\z/, css_select("[data-meta-winner] a.mm-open").first["aria-label"])

    @lisbon.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
    get metagame_path(tab: "winners")
    assert_select "[data-meta-winner]:first-child", text: /#{I18n.t('play.events.date_tba')}/
  end

  test "the cards with the part of the lists that runs each" do
    get metagame_path(tab: "cards")

    assert_select "[data-meta-card]", 1
    assert_select "[data-meta-card]", text: /Sol Ring/
    assert_select "[data-meta-card] [data-share]", text: "100%"
  end

  test "the search keeps each commander's place, its chip takes it back, and a tab drops it" do
    get metagame_path(q: "tivit", period: "all")

    assert_select "[data-meta-commander]", 1
    assert_select "[data-meta-commander] .rk-pos", text: "7"
    assert_select "[data-filter-chips] [data-chip]", text: /tivit/, count: 1
    assert_select "[data-meta-tab=winners][href=?]", metagame_path(period: "all", tab: "winners")

    get metagame_path(q: "nobody plays this")
    assert_select "[data-meta-empty]", text: "Nothing found."
  end

  test "twenty commanders, then Show all" do
    legends = Array.new(16) { |i| "Legend #{i}" }
    finished_tournament(at: 3.weeks.ago, country: "PT", name: "Big one", commanders: legends)

    get metagame_path
    assert_select "[data-meta-commander]", 20
    assert_select "a[data-meta-all][href=?]", metagame_path(all: 1), text: "Show all (23)"

    get metagame_path(all: 1)
    assert_select "[data-meta-commander]", 23
    assert_select "[data-meta-all]", 0
  end

  test "the filters narrow the page, stay on a tab and unknown values are ignored" do
    get metagame_path(country: "ES", period: "all", size: "nope", tab: "winners")

    assert_response :success
    assert_select "[data-figure=events]", text: "1"
    assert_select "[data-meta-winner]", 1
    assert_select "select[name=country] option[selected][value=ES]"
    assert_select "form[data-filter-bar] input[type=hidden][name=tab][value=winners]"
  end

  test "nothing finished yet: the page says so" do
    Tournament.where(id: [@lisbon.id, @madrid.id]).update_all(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations

    %w[commanders winners cards].each do |tab|
      get metagame_path(tab: tab)

      assert_response :success
      assert_select "[data-meta-empty]", text: I18n.t("site_metagame.empty")
      assert_select "[data-rankings-figures] dd, [data-meta-line]", 0
    end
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

  test "every tab reads in Portuguese and Spanish too" do
    %w[pt es].product(%w[commanders winners cards]).each do |locale, tab|
      get metagame_path(locale: locale, tab: tab, country: "PT", q: "a")
      assert_response :success
      assert_no_match(/translation[ _]missing/i, response.body)
    end
  end
end
