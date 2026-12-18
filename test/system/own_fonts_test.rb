# frozen_string_literal: true

require "application_system_test_case"

# The site's own fonts (owner, 2026-12-17). On a tournament's pages the Google Fonts stylesheet was swapped in on load
# (media print → all), so Turbo saw a new tag at every tab and put it in the head again, and every visit made the
# browser fetch from Google. Now the head keeps the same tags from tab to tab and the fonts come from this site.
class OwnFontsTest < ApplicationSystemTestCase
  HEAD = <<~JS
    (() => {
      let n = window.__headMark || 0;
      const tags = [...document.head.querySelectorAll("link[rel=stylesheet], link[rel=preload]")];
      return tags.map(t => {
        t.__mark ||= (window.__headMark = ++n);
        return t.__mark + " " + t.getAttribute("href");
      });
    })()
  JS

  FONTS = <<~JS
    (() => {
      const files = performance.getEntriesByType("resource").map(e => e.name).filter(n => /\\.woff2|fonts\\./.test(n));
      return { sora: document.fonts.check("700 16px Sora"), manrope: document.fonts.check("400 16px Manrope"),
               files: files };
    })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.hour.ago)
  end

  def pick_from_menu_bar(label)
    find("[data-tabs-drawer-open]").click
    assert_selector ".tabs-drawer[data-open=true]"
    within(".tabs-drawer") { click_link label }
    assert_selector "[data-tabs-drawer-here]", text: label
  end

  test "on a phone the tournament tabs keep the head's stylesheets and draw with the site's own fonts" do
    use_phone_viewport(width: 390, height: 844)
    visit play_event_path(@tournament.slug)
    first = page.evaluate_script(HEAD)
    assert_equal 4, first.size, "fonts.css, tailwind and the two preloaded fonts (#{first})"
    page.execute_script("window.__sameVisit = true")

    [I18n.t("play.nav.pairings"), I18n.t("play.nav.standings"), I18n.t("play.nav.event")].each do |label|
      pick_from_menu_bar(label)
      assert_equal first, page.evaluate_script(HEAD), "after #{label} the head has the same tags, not new ones"
      assert page.evaluate_script("window.__sameVisit === true"), "#{label} opened without reloading the whole page"
    end

    page.evaluate_async_script("document.fonts.ready.then(() => arguments[0]())")
    fonts = page.evaluate_script(FONTS)
    assert fonts["sora"] && fonts["manrope"], "Sora and Manrope are loaded (#{fonts})"
    assert_not_empty fonts["files"]
    assert(fonts["files"].all? { |url| url.start_with?("#{page.server_url}/assets/") }, fonts["files"].inspect)
  end

  # The fonts' stylesheet is tracked (data-turbo-track): if it differed between layouts, every move from one to another
  # would reload the whole page. The events list (application layout), the landing (public) and the event (play).
  test "moving between the layouts keeps the page, the fonts' tags are the same in each" do
    visit events_path
    page.execute_script("window.__sameVisit = true")

    [root_path, play_event_path(@tournament.slug), events_path].each do |path|
      page.execute_script("Turbo.visit(#{path.to_json})")
      assert_current_path path
      assert_selector "link[rel=stylesheet][href*='/assets/fonts']", visible: :all, count: 1
      assert page.evaluate_script("window.__sameVisit === true"), "#{path} opened without reloading the whole page"
    end
  end
end
