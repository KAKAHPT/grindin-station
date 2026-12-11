# frozen_string_literal: true

require "test_helper"

module Euro
  class PagesControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    LANGUAGES = %w[en pt es].freeze

    teardown { Features.settings = nil }

    def fill
      Championship.current.tap do |championship|
        championship.update!(
          season: "2027/28", city: "Roma", country: "IT", venue: "Palazzo dei Congressi",
          address: "Piazza John Kennedy 1", starts_on: Date.new(2028, 6, 3), ends_on: Date.new(2028, 6, 4), seats: 400,
          how_to_qualify: "Win a ticket at a circuit event.\n\nConfirm it with your organizer.",
          about: "The season's closing event.",
          schedule: [{ "day" => "2028-06-03", "title" => "Swiss rounds", "lines" => ["09:00 Player meeting"] },
                     { "day" => "2028-06-04", "title" => "Top cut", "lines" => ["09:30 Round 7"] }]
        )
      end
    end

    test "the page opens for a visitor and the top bar links to it" do
      get euro_path

      assert_response :success
      assert_select ".topbar-links a[href^='/euro']", text: "European Championship"
    end

    test "only the championship's page may frame the map: every other page keeps the site's own policy" do
      get euro_path
      assert_includes response.headers["Content-Security-Policy"], "frame-src 'self' https://www.openstreetmap.org"

      get root_path
      assert_not_includes response.headers["Content-Security-Policy"], "openstreetmap"
    end

    test "with the module off the page is not found and nothing links to it" do
      Features.settings = Features.launch

      get "/euro"
      assert_response :not_found

      get "/"
      assert_select "a[href^='/euro']", count: 0
    end

    test "the overview shows the name, where and when, and the seats, in the three languages" do
      fill

      LANGUAGES.each do |locale|
        get euro_path(locale: locale)

        assert_response :success
        assert_no_match(/translation[ _]missing/i, response.body, locale)
        assert_select "[data-euro-hero] h1", text: "cEDH European Championship"
        assert_select "[data-euro-hero]", text: /Roma/
        assert_select "[data-euro-hero]", text: /3–4 \p{L}+\.? 2028/
        assert_select "[data-euro-hero]", text: /400/
        assert_select "[data-euro-figure='qualified'] b", text: /400/
      end
    end

    test "the six tabs are drawn, and an unknown tab opens the overview" do
      fill
      get euro_path(tab: "nothing")

      assert_response :success
      assert_select "[data-euro-tabs] a", count: 6
      assert_select "[data-tabs-drawer] [data-euro-tabs-drawer] a", count: 6
      assert_select "[data-euro-tabs-drawer] a[aria-current='page'] svg", 1
      assert_select "nav.eu-tabs.tabs-has-drawer", 1
      assert_select "[data-euro-tabs] a[aria-current='page']", text: "Overview"
    end

    test "About shows how to qualify, the venue and one block per schedule day" do
      fill
      get euro_path(tab: "about")

      assert_select "[data-euro-tabs] a[aria-current='page']", text: "About the event"
      assert_select "[data-euro-how] p", count: 2
      assert_select "[data-euro-final]", text: /Palazzo dei Congressi/
      assert_select "[data-euro-final]", text: /Piazza John Kennedy 1/
      assert_select "[data-euro-day]", count: 2
      assert_select "[data-euro-day]", text: /09:00 Player meeting/
    end

    test "the map shows only with both coordinates, from OpenStreetMap" do
      championship = fill
      get euro_path(tab: "about")
      assert_select "iframe", count: 0

      championship.update!(latitude: 41.8359, longitude: 12.4781)
      get euro_path(tab: "about")
      assert_select "iframe[src^='https://www.openstreetmap.org/export/embed.html?']"
      assert_match(%r{frame-src 'self' https://www\.openstreetmap\.org}, response.headers["Content-Security-Policy"])
    end

    test "without photos there is no background; with photos one frame each" do
      championship = fill
      get euro_path
      assert_select "[data-euro-bg]", count: 0

      2.times do
        championship.photos.attach(io: file_fixture("cover1.jpg").open, filename: "p.jpg", content_type: "image/jpeg")
      end
      get euro_path
      assert_select "[data-euro-bg] i", count: 2
    end

    test "an empty championship opens in the three languages without empty boxes" do
      LANGUAGES.each do |locale|
        PagesController::TABS.each do |tab|
          get euro_path(locale: locale, tab: tab)

          assert_response :success
          assert_no_match(/translation[ _]missing/i, response.body, "#{locale} #{tab}")
          assert_select "[data-euro-figures], [data-euro-how], [data-euro-day], [data-euro-about-text], iframe",
                        count: 0
          assert_select "[data-euro-soon]"
        end
      end
    end

    test "typed texts are shown as text, never as markup" do
      Championship.current.update!(about: "<script>alert(1)</script>", how_to_qualify: "<b>x</b>")
      get euro_path(tab: "about")

      assert_select "[data-euro-about-text] script, [data-euro-how] b", count: 0
      assert_includes response.body, "&lt;script&gt;"
    end

    test "the sitemap lists the page only while the module is on" do
      get "/sitemap.xml"
      assert_includes response.body, "/euro</loc>"

      Features.settings = Features.launch
      Rails.cache.clear
      get "/sitemap.xml"
      assert_not_includes response.body, "/euro</loc>"
    end
  end
end
