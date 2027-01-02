# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center on a computer: the tab's call count in red (yellow on the white
# open tab could not be read), the bell switch over the judges, each table's foot with Call on the left and Add time at
# the right end, and no wide empty middle (the waiting calls and the calls a judge is at side by side, the tables
# filling the row).
class JudgeCenterReviewTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  setup do
    @tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    pods = @round.pods.order(:number).to_a
    JudgeCalls::Open.call(event: @tournament, pod: pods[0], reason: "Rules question")
    JudgeCalls::Open.call(event: @tournament, pod: pods[1], reason: "Missed trigger")
    taken = { status: "acknowledged", acknowledged_by_user_id: users(:organizer_user).id,
              acknowledged_at: 1.minute.ago }
    JudgeCall.where(pod_id: pods[1].id).update_all(taken) # rubocop:disable Rails/SkipsModelValidations
    page.driver.browser.manage.window.resize_to(1440, 1000)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(@tournament)
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "the tab's call count is red with white figures" do
    badge = find("[data-judge-calls-count]")
    red, green, blue = rgb(badge.evaluate_script("getComputedStyle(this).backgroundColor"))
    assert red > 180 && green < 100 && blue < 100, "badge background #{[red, green, blue]}"
    assert_equal [255, 255, 255], rgb(badge.evaluate_script("getComputedStyle(this).color"))
  end

  test "a table's foot: Call on the left and a little bigger, Add time at the right end" do
    card = find("[data-judge-table]", match: :first)
    box = card.evaluate_script(<<~JS)
      (() => {
        const r = (el) => el.getBoundingClientRect();
        const c = r(this), call = r(this.querySelector("[data-judge-open-call]")),
              add = r(this.querySelector("[data-time-menu] > summary"));
        return { left: call.left - c.left, right: c.right - add.right, callH: call.height, addH: add.height,
                 sameRow: Math.abs(call.top - add.top) < 12 };
      })()
    JS
    assert box["left"] < 24, box.inspect
    assert box["right"] < 24, box.inspect
    assert box["callH"] > box["addH"], box.inspect
    assert box["sameRow"], box.inspect
  end

  # Giving time must leave the page whole (it must never come back empty), by 2 and 5 minutes, by the typed ones and
  # by Enter in the field; the menu closes by itself each time.
  test "Add time: 2, 5 and typed minutes each add time and the page stays whole" do
    table = "[data-judge-table-grid] [data-judge-table]"
    { "+2 min" => -> { click_button "2 minutes" }, "+7 min" => -> { click_button "5 minutes" },
      "+14 min" => -> { type_minutes("7") && find("[data-custom-time] button").click },
      "+17 min" => -> { type_minutes("3").send_keys(:enter) } }.each do |now, give|
      within(first(table)) do
        find("[data-time-menu] summary").click
        instance_exec(&give)
      end
      assert_selector table, text: now
      assert_no_selector "[data-time-menu][open]"
      assert_page_whole
    end
  end

  test "typing nothing keeps the menu open, for the reason to be read" do
    within(first("[data-judge-table-grid] [data-judge-table]")) do
      find("[data-time-menu] summary").click
      find("[data-custom-time] button").click
      assert_selector "[data-time-menu][open] [data-custom-time] input:invalid"
    end
  end

  test "in a cut round, with Time called beside it, the menu stays inside the screen" do
    event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    event.update_columns(swiss_rounds_count: 1, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => 0, 2 => 0 })
    event.update_columns(state: Tournament.states[:single_elimination]) # rubocop:disable Rails/SkipsModelValidations
    event = Tournament.find(event.id)
    cut = event.rounds.create!(type: SingleEliminationRound, number: 2)
    cut.update!(published: true, started_at: Time.current)
    [1024, 700, 640].each do |width|
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: width, height: 800, deviceScaleFactor: 1, mobile: false)
      visit organizer_tournament_round_path(event, cut, locale: "pt")
      menu = first(".px-card [data-time-menu]")
      menu.find("summary").click
      left, right = menu.find(".seat-menu-panel").evaluate_script("(r => [r.left, r.right])(this.getBoundingClientRect())") # rubocop:disable Layout/LineLength
      assert_operator left, :>=, 8, "#{width} px"
      assert_operator right, :<=, width, "#{width} px"
      assert_button I18n.t("rounds.time_called", locale: :pt)
    end
  end

  test "on the round page the menu opens in sight, on a computer and on a phone" do
    visit organizer_tournament_round_path(@tournament, @round)
    [nil, :phone].each do |screen|
      use_phone_viewport if screen
      visit organizer_tournament_round_path(@tournament, @round)
      menu = all(".px-card [data-time-menu]").last
      menu.find("summary").click
      seen = menu.find(".seat-menu-panel").evaluate_script(<<~JS)
        (() => { const b = this.getBoundingClientRect(), x = b.left + b.width / 2;
          return [b.left >= 0 && b.right <= innerWidth && b.top >= 0 && b.bottom <= innerHeight + 1,
                  this.contains(document.elementFromPoint(x, b.top + 8)), this.contains(document.elementFromPoint(x, b.bottom - 12))]; })()
      JS
      assert_equal [true, true, true], seen, screen.inspect
      before = @tournament.pods.sum(:extra_time)
      menu.click_button "2 minutes"
      assert_no_selector "[data-time-menu][open]"
      assert_selector "#notices", text: "min of extra time"
      assert_equal before + 2, @tournament.pods.sum(:extra_time)
    end
  end

  test "the waiting calls and the calls a judge is at sit side by side, and the tables fill the row" do
    waiting = find("[data-judge-waiting]").evaluate_script("this.getBoundingClientRect().toJSON()")
    working = find("[data-judge-in-progress]").evaluate_script("this.getBoundingClientRect().toJSON()")
    assert_in_delta waiting["top"], working["top"], 2
    assert working["left"] > waiting["right"]

    tables = find("[data-judge-tables]").evaluate_script("this.getBoundingClientRect().width")
    cards = all("[data-judge-table]").map { |card| card.evaluate_script("this.getBoundingClientRect().width") }
    assert_equal 2, cards.size
    cards.each { |width| assert width > tables * 0.4, "table #{width} of #{tables}" }
  end

  # The three titles at one height (also with a table whose extra time is up), the buttons together
  # at the left, the search at the right end of their line.
  test "the three titles are level, the buttons at the left and the search on their line" do
    @round.update!(started_at: (@round.duration + 1.hour).ago)
    @round.pods.order(:number).last.update!(extra_time: 5)
    visit organizer_tournament_judge_calls_path(@tournament)
    assert_selector "[data-judge-time-up]"

    tops = ["[data-judge-waiting] h2", "[data-judge-in-progress] h2", "aside h2"].map { |title| box(title)["top"] }
    tops.each { |top| assert_in_delta tops.first, top, 0.5, tops.inspect }

    call = box("[data-judge-add-call] summary")
    team, players = %w[team players].map { |kind| box("[data-message-open=#{kind}]") }
    assert_in_delta box("[data-judge-waiting]")["left"], call["left"], 0.5
    assert_in_delta 8, team["left"] - call["right"], 0.5
    assert_in_delta 8, players["left"] - team["right"], 0.5
    search = box("label:has(> [data-judge-search])")
    assert_in_delta call["top"], search["top"], 0.5
    assert_in_delta box("[data-judge-tables]")["right"], search["right"], 0.5
  end

  test "Add call opens over the page and closes once the call is made" do
    tables = box("[data-judge-tables]")["top"]
    find("[data-judge-add-call] summary").click
    assert_in_delta tables, box("[data-judge-tables]")["top"], 0.5
    within("[data-judge-add-call]") { click_button I18n.t("organizer.judge_calls.add_call") }
    assert_selector "[data-judge-waiting-count]", text: "2"
    assert_no_selector "[data-judge-add-call][open]"
  end

  test "the bell switch sits over Judges of the event, level with the message buttons" do
    bell = find("aside [data-judge-bell-button]").evaluate_script("this.getBoundingClientRect().toJSON()")
    heading = find("aside h2", text: I18n.t("organizer.judge_calls.judges"))
    title = heading.evaluate_script("this.getBoundingClientRect().toJSON()")
    messages = find("[data-judge-message]").evaluate_script("this.getBoundingClientRect().toJSON()")
    assert bell["bottom"] <= title["top"], "bell #{bell} title #{title}"
    assert_in_delta messages["top"], bell["top"], 4
  end

  private

  def box(selector) = first(selector).evaluate_script("this.getBoundingClientRect().toJSON()")

  def type_minutes(text) = find("[data-custom-time] input[name=custom]").fill_in(with: text)

  def assert_page_whole
    assert_operator page.evaluate_script("document.querySelector('main').getBoundingClientRect().height"), :>, 400
    assert_selector "[data-judge-table-grid] [data-judge-table]", count: 2
  end

  def rgb(css) = css.scan(/\d+/).first(3).map(&:to_i)
end
