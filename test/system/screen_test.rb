# frozen_string_literal: true

require "application_system_test_case"

# The TV screen in a real browser: the tables climb when they do not fit and a new result shows under the clock.
class ScreenTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- the measuring scripts are here too
  # Visible boxes of the screen that leave the window, and the clock when it leaves its card.
  OUTSIDE_THE_WINDOW = <<~JS
    (() => {
      const out = []
      const boxes = "[data-screen] aside, [data-screen] article, [data-screen-latest], [data-screen] .sc-window"
      document.querySelectorAll(boxes).forEach((box) => {
        if (box.closest("[data-rolling]") && box.matches("article")) return
        const r = box.getBoundingClientRect()
        if (r.left < -1 || r.top < -1 || r.right > innerWidth + 1 || r.bottom > innerHeight + 1) out.push(box.tagName)
      })
      const clock = document.querySelector("[data-screen-clock] span").getBoundingClientRect()
      const card = document.querySelector("[data-screen] aside").getBoundingClientRect()
      if (clock.right > card.right - 4 || clock.left < card.left) out.push("clock")
      return out
    })()
  JS

  NAME_SIZE = <<~JS
    parseFloat(getComputedStyle(document.querySelector("[data-screen] article li [data-name]")).fontSize)
  JS

  # The numbers of the tables at least partly in the window.
  IN_THE_WINDOW = <<~JS
    (() => {
      const view = document.querySelector(".screen-tables .sc-window").getBoundingClientRect()
      return [...document.querySelectorAll(".screen-tables article[data-pod-number]")].filter((card) => {
        const box = card.getBoundingClientRect()
        return box.bottom > view.top + 1 && box.top < view.bottom - 1
      }).map((card) => Number(card.dataset.podNumber))
    })()
  JS

  # How far the tables have climbed, how far a whole turn takes them and how far it should: to the first copy.
  CLIMBED = "-new DOMMatrix(getComputedStyle(document.querySelector('.sc-tables')).transform).m42"
  CLIMB = <<~JS
    (() => {
      const frames = document.querySelector(".sc-tables").getAnimations()[0].effect.getKeyframes()
      return Math.round(-parseFloat(frames[1].transform.replace("translateY(", "")))
    })()
  JS
  LENGTH = "Math.round(document.querySelector('.screen-tables [data-roll-copy=line]').offsetTop)"

  setup do
    @tournament = TournamentBuilder.build(players: 104, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 37.minutes.ago)
  end

  test "26 tables climb and come in again from below; a reported table becomes the latest result" do
    travel_to(3.minutes.ago) { report(7, winner: 0) }
    travel_to(2.minutes.ago) { report(2, winner: nil) }
    report(4, winner: 2)
    window = page.driver.browser.manage.window
    size = window.size
    window.resize_to(1920, 1080)
    visit "#{play_screen_path(@tournament.slug)}?seconds=2"

    assert_selector "[data-screen-clock]", text: /\A\d\d:\d\d\z/
    assert_selector ".screen-tables[data-rolling]"
    assert_selector ".screen-tables article:not([data-roll-copy])", count: 26, visible: :all
    assert_selector ".screen-tables article[data-roll-copy=line][inert][aria-hidden=true]", count: 26, visible: :all
    assert_selector "[data-screen-latest]", text: /Table 4/i
    assert_selector "[data-screen-results] li", count: 2
    assert_selector "[data-screen-results] li:first-of-type", text: /Table 2\s+Draw/
    assert_selector "[data-screen-progress]", text: %r{3 / 26 TABLES FINISHED}i
    # Nine tables fill the right side: the names are read from across the room (20 px on the 1920 stage; the owner
    # asked for the first new-look size, 26 px, to be a little smaller, 2026-12-12).
    assert_operator page.evaluate_script(NAME_SIZE), :>=, 20

    # Always climbing: the window is full at any moment (one place of the last row is free), the last ones and then
    # the first ones again.
    seen = Set.new
    30.times do
      assert_operator (now = page.evaluate_script(IN_THE_WINDOW)).size, :>=, 8
      seen.merge(now)
      sleep 0.2
    end
    assert_equal (1..26).to_a, seen.sort
  ensure
    # The browser is shared by the tests that follow: give it back at the size it came with.
    window&.resize_to(size.width, size.height) if size
  end

  test "the whole screen scales with the window: nothing leaves it and the clock stays inside its card" do
    @tournament.update_columns(round_minutes: 150) # rubocop:disable Rails/SkipsModelValidations
    @round.update!(started_at: 5.seconds.ago)

    [[1920, 1080], [800, 600], [2560, 900], [420, 800]].each do |width, height|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: width, height: height,
                                                                            deviceScaleFactor: 1, mobile: false)
      visit play_screen_path(@tournament.slug)
      assert_selector "[data-screen-clock]", text: /\A149:\d\d\z/
      assert_selector ".screen-tables[data-rolling]"

      assert_equal [], outside_the_window, "#{width}x#{height}"
      assert_equal (width < height * 0.8).to_s, find("[data-screen]")["data-upright"], "#{width}x#{height}"
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "on an upright screen the latest results are whole, under the clock" do
    @tournament.update!(hide_finished_tables: true)
    (1..9).each { |table| travel_to((20 - table).minutes.ago) { report(table, winner: 0) } }
    upright
    visit play_screen_path(@tournament.slug)

    assert_selector "[data-screen][data-upright=true] [data-screen-latest]", text: /Table 9/i
    results = box("[data-screen-results]")
    latest = box("[data-screen-latest]")
    earlier = box(".sc-earlier")
    assert_operator latest["bottom"], :<=, results["bottom"]
    assert_operator earlier["height"], :>=, 150, "three of the earlier ones in sight, the others climbing"
    assert_operator earlier["bottom"], :<=, results["bottom"] + 1
    assert_selector ".sc-earlier[data-rolling]"
    assert_equal [], outside_the_window
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "upright, a live refresh keeps the tables where they are" do
    upright
    visit "#{play_screen_path(@tournament.slug)}?seconds=60"
    assert_selector "[data-upright=true] .screen-tables[data-rolling]"
    page.execute_script("document.querySelector('.sc-tables').getAnimations()[0].currentTime = 70000")
    before = page.evaluate_script(CLIMBED)
    2.times { refresh_live }

    assert_in_delta before, page.evaluate_script(CLIMBED), 150
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "upright, the tables that come back after the last one finished climb their whole length" do
    @tournament.update!(hide_finished_tables: true)
    (1..26).each { |table| report(table, winner: 0) }
    upright
    visit play_screen_path(@tournament.slug)
    assert_selector "[data-screen-all-finished]"
    refresh_live
    @tournament.update!(hide_finished_tables: false)
    refresh_live

    assert_selector "[data-upright=true] .screen-tables[data-rolling]"
    assert_equal page.evaluate_script(LENGTH), page.evaluate_script(CLIMB)
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  test "the keyboard on a name below the window does not move the window" do
    visit play_screen_path(@tournament.slug)
    assert_selector ".screen-tables[data-rolling]"
    page.execute_script(<<~JS)
      const name = document.querySelector(".screen-tables article[data-pod-number='25']")
      name.tabIndex = 0
      name.focus()
    JS

    assert_equal 0, page.evaluate_script("document.querySelector('.screen-tables .sc-window').scrollTop")
  end

  test "a live refresh keeps the tables where they are, and a finished one leaves without moving the others back" do
    @tournament.update!(hide_finished_tables: true)
    visit "#{play_screen_path(@tournament.slug)}?seconds=60"
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    page.execute_script("document.querySelector('.sc-tables').getAnimations()[0].currentTime = 70000")
    before = page.evaluate_script(IN_THE_WINDOW)
    assert_not_includes before, 1

    report(1, winner: 0)
    LiveBroadcasts.each_locale do |locale|
      Turbo::StreamsChannel.broadcast_refresh_to(LiveBroadcasts.pairings_stream(@tournament.id, locale))
    end
    assert_selector ".screen-tables article:not([data-roll-copy])", count: 25, visible: :all
    assert_selector "[data-screen-latest]", text: /Table 1/i
    assert_operator (before & page.evaluate_script(IN_THE_WINDOW)).size, :>=, 6
    assert_selector ".screen-tables article[data-roll-copy=line]", count: 25, visible: :all
  end

  test "nine tables stand still, with no copies" do
    small = TournamentBuilder.build(players: 36, organizer: event_organizers(:standard_organizer))
    small.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 1.minute.ago)
    visit play_screen_path(small.slug)

    assert_selector ".screen-tables article", count: 9
    assert_no_selector "[data-rolling]"
    assert_equal [], outside_the_window
  end

  private

  def box(part) = find(part).evaluate_script("this.getBoundingClientRect().toJSON()")

  def upright
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 1080, height: 1920,
                                                                          deviceScaleFactor: 1, mobile: false)
  end

  # Somebody else's change reaches the screen, as the stream asks for it: the page is drawn again in place.
  def refresh_live
    page.execute_script(<<~JS)
      window.drawn = false
      addEventListener("turbo:render", () => { window.drawn = true }, { once: true })
      import("@hotwired/turbo-rails").then(({ Turbo }) => Turbo.session.refresh(document.baseURI))
    JS
    page.document.synchronize { raise Capybara::ElementNotFound, "no refresh" unless page.evaluate_script("window.drawn") }
    sleep 0.2 # the stage is fitted a frame later
  end

  def outside_the_window = page.evaluate_script(OUTSIDE_THE_WINDOW)

  def report(number, winner:)
    @round.pods.find_by!(number: number).seatings.order(:order).each_with_index do |seating, index|
      type =
        if winner.nil? then Draw
        elsif index == winner then Win
        else Loss
        end
      type.create!(round: @round, event_participant_id: seating.event_participant_id)
    end
  end
end
