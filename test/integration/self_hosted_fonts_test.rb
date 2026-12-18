# frozen_string_literal: true

require "test_helper"

# The site's own fonts (owner, 2026-12-17): Sora and Manrope come from this site, never from Google Fonts. Before, a
# visit made every browser connect to Google, and on the tournament pages the Google stylesheet went into the head
# again at every tab (its print-media swap changed the tag, so Turbo took it for a new stylesheet each time).
class SelfHostedFontsTest < ActionDispatch::IntegrationTest
  GOOGLE = /fonts\.(googleapis|gstatic)\.com/
  ERROR_PAGES = %w[400 404 406-unsupported-browser 422 500].freeze

  def fonts_sheet_href
    css_select("link[rel=stylesheet][href*='/assets/fonts']").first&.[]("href")
  end

  def font_urls(css) = css.scan(/url\("?([^")]+\.woff2)"?\)/).flatten.uniq

  test "every page layout links the site's own fonts and nothing from Google" do
    tournament = events(:finished_tournament)
    pages = [root_path, events_path, privacy_path, new_session_path, play_event_path(tournament.slug),
             play_standings_path(tournament.slug), play_timer_path(tournament.slug), play_screen_path(tournament.slug)]

    pages.each do |path|
      get path
      assert_response :success
      assert_no_match GOOGLE, response.body, "#{path} still loads Google Fonts"
      assert_select "link[rel=stylesheet][href*='/assets/fonts'][data-turbo-track=reload]", 1, path
      assert_select "link[rel=preload][as=font][type='font/woff2'][crossorigin]", 2, path
    end
  end

  test "the fonts stylesheet serves Sora and Manrope from this site, every subset and weight the pages use" do
    get root_path
    get fonts_sheet_href
    assert_response :success
    css = response.body

    urls = font_urls(css)
    # Sora: Latin and Latin Extended; Manrope: those, Cyrillic, Cyrillic Extended, Greek and Vietnamese.
    assert_equal 8, urls.size
    assert(urls.all? { |url| url.start_with?("/assets/") && url.end_with?(".woff2") }, urls.inspect)
    # Google's own rules, one per weight and character set: Sora 300 600 700 800 in 2 sets, Manrope 400 500 600 700
    # in 6 (a weight range would draw Sora 400 and 500 heavier than before).
    weights =
      css.scan(/font-family: "(\w+)";\s*font-style: normal;\s*font-weight: (\d+);/)
        .group_by(&:first).transform_values { |faces| faces.map(&:last).tally }
    assert_equal({ "300" => 2, "600" => 2, "700" => 2, "800" => 2 }, weights["Sora"])
    assert_equal({ "400" => 6, "500" => 6, "600" => 6, "700" => 6 }, weights["Manrope"])
    assert_equal 32, css.scan("font-display: swap;").size
    assert_equal 32, css.scan("unicode-range: ").size

    urls.each do |url|
      get url
      assert_response :success
      assert response.body.start_with?("wOF2"), "#{url} is a woff2 font"
    end
  end

  test "the preloaded fonts are the latin files the stylesheet uses" do
    get play_event_path(events(:finished_tournament).slug)
    preloads = css_select("link[rel=preload][as=font]").pluck("href")
    get fonts_sheet_href

    assert_equal 2, preloads.size
    assert_empty preloads - font_urls(response.body)
    assert(preloads.all? { |href| href.include?("-latin-") }, preloads.inspect)
  end

  test "the content security policy allows no Google font host and no inline handler" do
    get root_path

    policy = response.headers["Content-Security-Policy"]
    assert_no_match GOOGLE, policy
    assert_no_match(/unsafe-hashes/, policy)
    assert_match(/font-src 'self'/, policy)
  end

  test "the static error pages use the site's own fonts" do
    ERROR_PAGES.each do |name|
      html = Rails.public_path.join("#{name}.html").read
      assert_no_match GOOGLE, html, "#{name}.html still loads Google Fonts"

      urls = font_urls(html)
      assert_equal 2, urls.size, "#{name}.html: Sora and Manrope latin"
      urls.each do |url|
        get url
        assert_response :success, "#{name}.html: #{url}"
        assert response.body.start_with?("wOF2")
      end
    end
  end

  # Every file kept in git under public/ is served as it is (owner, 2026-12-18: the old design mockups that still
  # called Google were taken off). Only what git keeps: mockups on someone's own computer are not the site.
  test "no file the site serves from public/ calls Google Fonts" do
    served = IO.popen(%w[git ls-files -z public], chdir: Rails.root, &:read).split("\0")
    assert_includes served, "public/404.html"

    calling = served.select { |path| path.match?(/\.(html|css|js)\z/) && Rails.root.join(path).read.match?(GOOGLE) }
    assert_empty calling
  end

  test "the privacy notice no longer names Google Fonts, in any language" do
    %w[en pt es].each do |locale|
      get privacy_path(locale: locale)
      assert_no_match(/Google Fonts/, response.body, locale)
    end
  end

  test "the privacy list keeps OpenStreetMap's map right after Nominatim" do
    get privacy_path

    items = css_select("[data-privacy] li").map { |li| li.text.squish }
    nominatim = items.index(I18n.t("privacy.recipients.nominatim"))
    assert_equal I18n.t("privacy.recipients.osm_map"), items[nominatim + 1]
  end
end
