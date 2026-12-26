# frozen_string_literal: true

require "application_system_test_case"

# /events on a phone (owner, 2026-12-22): no banner; the search takes the row with Filters at its right and stays under
# the top bar on the way down; Upcoming · Past, Grid · List and the filters come in from the right.
class EventsPhoneBarTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one test per thing the bar does
  BAR = "[data-desk-bar]"

  setup do
    # The fixtures all start at the same moment, so the league could land among the four Upcoming events: then the
    # Leagues list is gone and the page is too short to scroll. Starting last, it always keeps its own list.
    League.update_all(start_time: 3.weeks.from_now, end_time: 4.weeks.from_now) # rubocop:disable Rails/SkipsModelValidations
    8.times do
      TournamentBuilder.build(players: 1, organizer: event_organizers(:standard_organizer), state: :registration_open)
    end
    use_phone_viewport(width: 390, height: 700)
  end

  def box(selector)
    page.evaluate_script("document.querySelector(#{selector.to_json}).getBoundingClientRect().toJSON()")
  end

  # The drawer once it has stopped sliding in.
  def settled_panel
    page.document.synchronize(3) do
      panel = box("#filter-fold-panel")
      width = page.evaluate_script("window.innerWidth")
      raise Capybara::ExpectationNotMet, "still sliding" if (panel["right"] - width).abs > 1

      panel
    end
  end

  # The filter-fold class of what a finger touches at the middle of an element.
  def on_top_at(selector)
    page.evaluate_script(<<~JS)
      (() => {
        const { left, top, width, height } = document.querySelector(#{selector.to_json}).getBoundingClientRect();
        const touched = document.elementFromPoint(left + width / 2, top + height / 2);
        return touched.closest("[class*=filter-fold]")?.classList[0];
      })()
    JS
  end

  def scroll_down
    page.execute_script("window.scrollTo({ top: 750, behavior: 'instant' })")
    assert_operator page.evaluate_script("window.scrollY"), :>, 500, "the page is long enough"
    assert_selector "#{BAR}[data-stuck]"
  end

  test "no banner and no switch above: the search with Filters at the right, in every language" do
    [[390, "en"], [360, "pt"], [360, "es"]].each do |width, locale|
      use_phone_viewport(width: width, height: 700)
      visit events_path(locale: locale)
      assert_selector "[data-list-header] h1", visible: :all
      assert_no_selector "#list-banner-art, [data-list-filter], [data-phone-when]", visible: :visible
      assert_no_selector "[data-filter-chips]", visible: :visible
      assert_operator box("[data-list-header]")["height"], :<=, 1, "the header takes no room"

      search = box("form[data-filter-bar] > label")
      button = box("[data-filter-fold-toggle]")
      assert_in_delta search["top"], button["top"], 3
      assert_operator search["width"], :>, width * 0.55
      assert_in_delta width - 16, button["right"], 8, "Filters ends at the page's edge"
      assert_no_selector "[data-view-switch], [data-phone-view]", visible: :visible
      assert page.evaluate_script("document.documentElement.scrollWidth <= window.innerWidth")
    end
  end

  # Owner on staging, 2026-12-22: not above the page, chosen with the filters; Upcoming unless one picks Past.
  test "Upcoming · Past is with the filters, starts on Upcoming, and Past shows as a chip that takes it back" do
    [["en", 390], ["pt", 360], ["es", 360]].each do |locale, width|
      use_phone_viewport(width: width, height: 700)
      visit events_path(locale: locale)
      find("[data-filter-fold-toggle]").click
      settled_panel
      assert_selector "[data-phone-when] a[aria-current=page]", text: I18n.t("lists.upcoming", locale: locale)
      halves = page.evaluate_script("[...document.querySelectorAll('[data-phone-when] a')]" \
                                    ".map((a) => a.getBoundingClientRect().width)")
      assert_in_delta(*halves, 2)

      find("[data-phone-when] a", text: I18n.t("lists.past", locale: locale)).click
      assert_current_path(/filter=past/)
      assert_selector ".filter-fold-panel[data-open] [data-phone-when] a[aria-current=page]",
                      text: I18n.t("lists.past", locale: locale)
      assert_selector "[data-upcoming-event='#{events(:finished_tournament).slug}']", visible: :all
      find("[data-filter-fold-done]").click
      assert_no_selector "[data-phone-when]", visible: :visible

      assert_selector "[data-phone-chip]", text: I18n.t("lists.past", locale: locale)
      find("[data-phone-chip] a").click
      assert_no_current_path(/filter=past/)
      assert_no_selector "[data-filter-chips]", visible: :visible
    end
  end

  test "Past stays while the filters change, and Clear all goes back to Upcoming" do
    visit events_path(filter: "past", q: "Tournament")
    assert_selector "[data-chip]", count: 2
    find("[data-filter-fold-toggle]").click
    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    assert_current_path(/filter=past.*sort=|sort=.*filter=past/)
    find("[data-filter-fold-done]").click
    find("[data-clear-all]").click
    assert_no_current_path(/q=|filter=past/)
    assert_no_selector "[data-filter-chips]", visible: :visible
  end

  test "a new visit after Past starts on Upcoming again" do
    visit events_path(filter: "past")
    assert_selector "[data-phone-chip]"
    visit root_path
    visit events_path
    assert_no_selector "[data-phone-chip]"
    find("[data-filter-fold-toggle]").click
    assert_selector "[data-phone-when] a[aria-current=page]", text: "Upcoming"
  end

  test "Grid · List is with the filters and still changes the list" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    find("[data-phone-view] a", text: "List").click
    assert_current_path(/view=list/)
    assert_selector ".filter-fold-panel[data-open] [data-phone-view] a[aria-pressed=true]", text: "List"
    click_button "Show results"
    assert_no_selector "[data-phone-view]", visible: :visible
  end

  # The computer's drawer (owner, 2026-12-22: opened under the row, the filters pushed the list down).
  test "the filters come in from the right over the page, on every page that has them" do
    [events_path, circuits_path, rankings_path].each do |path|
      visit path
      before = box("[data-filter-fold-toggle]")["top"]
      find("[data-filter-fold-toggle]").click
      assert_selector ".filter-fold-panel[data-open] select", visible: :visible, minimum: 3
      panel = settled_panel
      assert_in_delta 390, panel["right"], 1, path
      assert_operator panel["left"], :>, 40, "the page shows at its side"
      assert_operator box(".filter-fold-panel select")["height"], :<=, 44
      assert_equal [0, 700], panel.values_at("top", "bottom").map(&:round), path
      assert_in_delta before, box("[data-filter-fold-toggle]")["top"], 1, "nothing moved behind it"
      assert_equal "filter-fold-close", on_top_at("[data-filter-fold-close]"), "the drawer is over the top bar"
      page.execute_script("document.elementFromPoint(12, 350).click()")
      assert_no_selector ".filter-fold-panel select", visible: :visible
    end
  end

  test "the row stays under the top bar on the way down, with the filters open too" do
    visit events_path
    scroll_down
    bar = box("[data-topbar], .topbar")
    assert_in_delta bar["bottom"], box(BAR)["top"], 2
    assert_operator box("form[data-filter-bar] > label")["bottom"], :<, 130

    find("[data-filter-fold-toggle]").click
    assert_selector "form[data-filter-bar] select", visible: :visible, minimum: 4
    assert_equal [0, 700], settled_panel.values_at("top", "bottom").map(&:round)
    assert_in_delta bar["bottom"], box(BAR)["top"], 2, "the bar is still under the top bar"
    assert_operator page.evaluate_script("window.scrollY"), :>, 500, "the page stays where it was"
  end

  test "searching or filtering from far down shows the results from their start" do
    event = TournamentBuilder.build(players: 1, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    event.update!(name: "Torre de Belém Open")
    visit events_path
    scroll_down
    find("form[data-filter-bar] input[type=search]").send_keys("Torre de Bel")
    assert_current_path(/q=Torre/)
    assert_selector "a[href*='/t/#{event.slug}']", visible: :visible
    first = page.evaluate_script("[...document.querySelectorAll(\"a[href*='/t/#{event.slug}']\")]" \
                                 ".find((a) => a.offsetParent).getBoundingClientRect().top")
    assert_operator first, :>=, box(BAR)["bottom"] - 2
    assert_operator first, :<, 700

    visit events_path
    scroll_down
    find("[data-filter-fold-toggle]").click
    find("[data-phone-view] a", text: "List").click
    assert_current_path(/view=list/)
    page.document.synchronize(3) do
      now = page.evaluate_script("window.scrollY")
      raise Capybara::ExpectationNotMet, "still at #{now}" unless now < 400
    end
  end

  test "leaving the search box, or a link opened in another tab, keeps the page where the reader is" do
    visit events_path
    find("form[data-filter-bar] input[type=search]").send_keys("T")
    assert_current_path(/q=T/)
    scroll_down
    before = page.evaluate_script("window.scrollY")
    page.execute_script("document.activeElement.blur()")
    page.execute_script(<<~JS)
      const link = document.querySelector("[data-phone-view] a");
      link.addEventListener("click", (event) => event.preventDefault());
      link.dispatchEvent(new MouseEvent("click", { bubbles: true, cancelable: true, ctrlKey: true, metaKey: true }));
    JS
    assert_in_delta before, page.evaluate_script("window.scrollY"), 2
  end

  test "left with the filters open, the page does not come back covered by them" do
    visit root_path
    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open]"
    page.go_back
    assert_current_path root_path
    visit events_path
    assert_selector "[data-filter-fold-toggle][aria-expanded=false]"
    assert_no_selector ".filter-fold-panel[data-open]", visible: :all
  end

  test "open at the end of the page, the drawer is whole and over the footer" do
    visit events_path
    page.execute_script("window.scrollTo({ top: document.body.scrollHeight, behavior: 'instant' })")
    page.execute_script("document.querySelector('[data-filter-fold-toggle]').click()")
    settled_panel
    assert_equal "filter-fold-panel", on_top_at("[data-filter-fold-done]")
    under = page.evaluate_script("document.elementFromPoint(300, 690).closest('.filter-fold-panel') !== null")
    assert under, "the footer covers the end of the drawer"
    # Safari cuts a fixed box inside a sticky bar at the edge of a clipping box (the event tabs' menu, 2026-12-09).
    clips = page.evaluate_script(<<~JS)
      (() => {
        const found = [];
        for (let box = document.querySelector(".phone-bar").parentElement; box !== document.body; box = box.parentElement)
          if (getComputedStyle(box).overflow !== "visible") found.push(box.className);
        return found.join(" | ");
      })()
    JS
    assert_equal "", clips
  end

  test "a tablet and a computer keep theirs" do
    page.current_window.resize_to(1024, 900)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    visit events_path
    assert_selector "#list-banner-art", visible: :visible
    assert_selector "[data-view-switch]", visible: :visible
    find("[data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open] select", visible: :visible, minimum: 3
    assert_no_selector "[data-phone-view], [data-phone-when], [data-filter-fold-done]", visible: :visible
    assert_equal "static", page.evaluate_script("getComputedStyle(document.querySelector('#{BAR}')).position")
    find("[data-filter-fold-close]").click
    visit events_path(filter: "past")
    assert_selector "[data-list-header] [data-list-filter] a.seg-on", text: "Past"
    assert_no_selector "[data-filter-chips]", visible: :visible
    visit events_path(filter: "past", q: "Tournament")
    assert_selector "[data-chip]", count: 1
    find("[data-clear-all]").click
    assert_no_current_path(/q=/)
    assert_current_path(/filter=past/)
  ensure
    page.current_window.resize_to(1280, 960)
  end
end
