# frozen_string_literal: true

require "application_system_test_case"

# The live counter (owner, 2026-12-05): opened from My table or My round, four lives in seat order clockwise from
# the top left, the round clock (extra time counts down after it), Call a judge above the logo and the result
# reported from the logo. The lives stay on the device (localStorage, every tab) and a refresh keeps the counter open
# (owner, 2026-12-11); otherwise it opens only from its button (leaving the page and coming back does not reopen it),
# stays open for its own buttons (judge, start clock), and its centre always offers Close the clock.
class LiveCounterTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  test "a tournament table: lives, clock, extra time, judge and the result from the counter" do # rubocop:disable Metrics/BlockLength
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update!(result_confirmation: "none", self_report_enabled: true)
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    pod = round.pods.order(:number).first
    player = pod.seatings.order(:order).first.event_participant
    user = player.player.user
    user.update!(password: "password123")
    minutes = round.duration.to_i / 60

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click

    within "dialog.lcx[open]" do
      seats = all("[data-quadrant]").map { |quadrant| quadrant["data-quadrant"].to_i }
      assert_equal [1, 2, 3, 4], seats
      assert_selector "[data-quadrant='1'][data-me]"
      find("[data-quadrant='2'] .lcx-tap-minus").click
      find("[data-quadrant='2'] .lcx-tap-minus").click
      find("[data-quadrant='3'] .lcx-tap-plus").click
      assert_selector "[data-quadrant='2'] .lcx-life", text: "38"
      assert_selector "[data-quadrant='3'] .lcx-life", text: "41"
      assert_selector "[data-counter-clock]", text: /Round 1/i
      assert_selector "[data-counter-clock] .lcx-clock-time", text: /\A(?:#{minutes - 11}|#{minutes - 10}):\d\d\z/
      assert_selector "[data-call-judge]"
    end
    # On a phone the centre turns to face seat 1's side and the quadrants turn to their players.
    assert_not_equal "none", page.evaluate_script("getComputedStyle(document.querySelector('.lcx-center')).transform")

    # A judge gives the table extra time and the page reloads: the counter is closed (it opens only from its
    # button) and opens again with the same lives.
    pod.update!(extra_time: 5)
    visit play_me_path(tournament.slug)
    assert_selector "#my_table [data-table-number]"
    assert_no_selector "dialog.lcx[open]"
    find("[data-open-clock]").click
    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant='2'] .lcx-life", text: "38"
      assert_selector "[data-counter-extra]", text: "+5 min"
    end

    # The round is over: the extra time counts down on its own, then time is up.
    round.update!(started_at: (minutes + 2).minutes.ago)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    within "dialog.lcx[open] [data-counter-clock]" do
      assert_text(/Extra time/i)
      assert_selector ".lcx-clock-time", text: /\A0[23]:\d\d\z/
      assert_no_selector "[data-counter-extra]"
    end
    round.update!(started_at: (minutes + 6).minutes.ago)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    within("dialog.lcx[open] [data-counter-clock]") { assert_text(/Time's up/i) }

    # The sheet's Close the clock closes the counter: My table is underneath, and it stays closed after a reload.
    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      within(".lcx-sheet") { find("[data-counter-close]").click }
    end
    assert_no_selector "dialog.lcx[open]"
    assert_selector "#my_table [data-table-number]"
    visit play_me_path(tournament.slug)
    assert_no_selector "dialog.lcx[open]"
    find("[data-open-clock]").click

    assert_difference -> { JudgeCall.count }, 1 do
      within("dialog.lcx[open]") { find("[data-call-judge]").click }
      assert_selector "dialog.lcx[open] [data-judge-called]"
    end

    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      within(".lcx-sheet") { click_button I18n.t("play.i_won") }
    end
    assert_no_selector "dialog.lcx[open]"
    assert_selector "[data-report-status]", text: /finished/i
    assert_predicate pod.reload, :finished?

    # Nothing left to report: the centre still opens the sheet, with Close the clock.
    find("[data-open-clock]").click
    within "dialog.lcx[open]" do
      assert_no_selector "[data-counter-report]"
      find("[data-counter-centre]").click
      within(".lcx-sheet") { find("[data-counter-close]").click }
    end
    assert_no_selector "dialog.lcx[open]"
    assert_selector "#my_table [data-table-number]"
  end

  # Owner, 2026-12-11: a refresh must never lose the lives, and the counter stays open after it; the lives are the
  # same in another tab of the phone (My table opened from a notice).
  test "a refresh keeps the counter open with its lives, and another tab sees the same lives" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    within "dialog.lcx[open]" do
      3.times { find("[data-quadrant='2'] .lcx-tap-minus").click }
      assert_selector "[data-quadrant='2'] .lcx-life", text: "37"
    end

    page.driver.browser.navigate.refresh
    within("dialog.lcx[open]") { assert_selector "[data-quadrant='2'] .lcx-life", text: "37" }

    other = open_new_window
    within_window(other) do
      visit play_me_path(tournament.slug)
      assert_no_selector "dialog.lcx[open]"
      find("[data-open-clock]").click
      within("dialog.lcx[open]") { assert_selector "[data-quadrant='2'] .lcx-life", text: "37" }
    end
    other.close
  end

  # Owner, 2026-12-11: the phone's screen must not lock while the counter is open (Screen Wake Lock), asked again
  # when the page comes back into view (the browser drops the lock when it is hidden) and let go when it closes.
  test "the open counter keeps the phone's screen on and lets it go when closed" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    page.execute_script(FAKE_WAKE_LOCK)
    find("[data-open-clock]").click
    assert_selector "dialog.lcx[open]"
    assert_equal ["request:screen"], wake_log

    # The browser drops the lock when the page is hidden; on its return the counter asks again.
    page.execute_script(<<~JS)
      window.wakeLog = [];
      window.wakeLockNow.released = true;
      document.dispatchEvent(new Event("visibilitychange"));
    JS
    assert_equal ["request:screen"], wake_log

    within("dialog.lcx[open]") { find("[data-counter-centre]").click }
    within(".lcx-sheet") { find("[data-counter-close]").click }
    assert_no_selector "dialog.lcx[open]"
    assert_includes wake_log, "release"
  end

  # Owner, 2026-12-05: leaving My table with the counter open (the phone's back gesture, a link) must not bring the
  # counter back when the player returns: it opens again only from its button.
  test "leaving My table with the counter open does not bring it back" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update!(self_report_enabled: true)
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    within("dialog.lcx[open]") { find("[data-quadrant='2'] .lcx-tap-minus").click }

    page.execute_script("Turbo.visit(#{play_pairings_path(tournament.slug).to_json})")
    assert_selector "[data-pairing-table]"
    page.go_back
    assert_selector "#my_table [data-table-number]"
    assert_no_selector "dialog.lcx[open]"

    page.execute_script("Turbo.visit(#{play_pairings_path(tournament.slug).to_json})")
    assert_selector "[data-pairing-table]"
    page.execute_script("Turbo.visit(#{play_me_path(tournament.slug).to_json})")
    assert_selector "#my_table [data-table-number]"
    assert_no_selector "dialog.lcx[open]"

    find("[data-open-clock]").click
    within("dialog.lcx[open]") { assert_selector "[data-quadrant='2'] .lcx-life", text: "39" }
  end

  test "a league table: the clock starts from the counter and the result is reported from its centre" do # rubocop:disable Metrics/BlockLength
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.update!(result_confirmation: "none")
    players = league.event_participants.order(:created_at).to_a
    user = User.create!(name: players[0].name, email_address: "counter-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    players[0].update!(player: user.player)
    table = Leagues::Tables::Open.call(league: league, participant: players[0])
    players[1..3].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }

    use_phone_viewport
    sign_in_as(user)
    visit league_path(league, tab: "mine")
    within("[data-league-counter]") { find("[data-open-clock]").click }

    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant]", count: 4
      # Tables start when they are ready: no time until a player starts the round.
      assert_no_selector ".lcx-clock-time"
      assert_selector "[data-counter-start]"
      find("[data-quadrant='4'] .lcx-tap-minus").click
      assert_selector "[data-call-judge]"
      click_button I18n.t("live_counter.start_clock")
    end

    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant='4'] .lcx-life", text: "39"
      assert_no_selector "[data-counter-start]"
      assert_selector "[data-counter-clock] .lcx-clock-time", text: format("%02d:", league.round_minutes - 1)
    end
    assert table.reload.pod.clock_started_at

    within "dialog.lcx[open]" do
      find("[data-counter-report]").click
      accept_confirm { within(".lcx-sheet") { click_button I18n.t("leagues.tables.i_won") } }
    end
    assert_text I18n.t("leagues.tables.notices.reported")
    assert_predicate table.reload.pod, :finished?
  end

  # Owner, 2026-12-09, on a phone: every life total sits in the middle of its quadrant (taps on the left seats
  # scrolled their hidden overflow and cut the number off), the change (−3, +1) sits centred under the number, and
  # there is no × to close by mistake: the counter closes only from its centre mark.
  test "on a phone the numbers stay centred and only the centre closes the counter" do # rubocop:disable Metrics/BlockLength
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click

    within "dialog.lcx[open]" do
      assert_no_selector ".lcx-close"
      (1..4).each do |seat|
        2.times { find("[data-quadrant='#{seat}'] .lcx-tap-minus").click }
        find("[data-quadrant='#{seat}'] .lcx-tap-plus").click
      end
    end

    spots = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lcx-q[data-quadrant]")].map((q) => {
        const c = (el) => { const b = el.getBoundingClientRect(); return [b.left + b.width / 2, b.top + b.height / 2, b]; };
        const [qx, qy, qb] = c(q), [lx, ly] = c(q.querySelector(".lcx-life")), [dx, dy, db] = c(q.querySelector(".lcx-delta"));
        const inside = db.left >= qb.left && db.right <= qb.right && db.top >= qb.top && db.bottom <= qb.bottom;
        return { seat: q.dataset.quadrant, lifeOff: Math.round(Math.hypot(lx - qx, ly - qy)),
                 deltaInLine: Math.min(Math.abs(dx - lx), Math.abs(dy - ly)) < 2, inside, scroll: q.scrollLeft + q.scrollTop };
      })
    JS
    spots.each do |spot|
      assert_equal 0, spot["scroll"], "seat #{spot['seat']}: the quadrant never scrolls"
      assert_operator spot["lifeOff"], :<=, 60, "seat #{spot['seat']}: the life sits near the quadrant's middle"
      assert spot["deltaInLine"], "seat #{spot['seat']}: the change is centred under the life"
      assert spot["inside"], "seat #{spot['seat']}: the change is inside its quadrant"
    end

    within "dialog.lcx[open]" do
      find("[data-counter-centre]").click
      within(".lcx-sheet") { find("[data-counter-close]").click }
    end
    assert_no_selector "dialog.lcx[open]"
  end

  # Owner, 2026-12-14: with long commander names the left column grew and the right-hand lives were cut off.
  test "on a phone the four quadrants are the same size whatever the commander names" do # rubocop:disable Metrics/BlockLength
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update!(show_commanders_in_standings: true)
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    seatings = round.pods.order(:number).first.seatings.order(:order).to_a
    seatings.first(2).each do |seating|
      seating.event_participant.update_column(:commander, "Malcolm, Alluring Scoundrel / Kraum, Ludevic's Opus") # rubocop:disable Rails/SkipsModelValidations
    end
    user = seatings.first.event_participant.player.user
    user.update!(password: "password123")

    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_selector "dialog.lcx[open] .lcx-cmd", minimum: 2

    boxes = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lcx-q[data-quadrant]")].map((q) => {
        const b = q.getBoundingClientRect(), l = q.querySelector(".lcx-life").getBoundingClientRect();
        return { seat: q.dataset.quadrant, w: b.width, h: b.height,
                 onScreen: b.left >= 0 && b.right <= window.innerWidth && b.top >= 0 && b.bottom <= window.innerHeight,
                 inside: l.left >= b.left && l.right <= b.right && l.top >= b.top && l.bottom <= b.bottom };
      })
    JS
    assert_equal 4, boxes.size
    assert_operator boxes.pluck("w").minmax.reduce(:-).abs, :<=, 1, "same width: #{boxes.inspect}"
    assert_operator boxes.pluck("h").minmax.reduce(:-).abs, :<=, 1, "same height: #{boxes.inspect}"
    boxes.each do |b|
      assert b["onScreen"], "seat #{b['seat']}: the quadrant stays on the screen: #{boxes.inspect}"
      assert b["inside"], "seat #{b['seat']}: the life is whole inside its quadrant"
    end
  end

  # Owner, 2026-12-09: the counter stays completely still on a phone: taps never scroll, zoom, bounce or select it,
  # and the page under it is locked while it is open.
  test "on a phone the open counter cannot scroll, zoom or select" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_selector "dialog.lcx[open]"

    still = page.evaluate_script(<<~JS)
      (() => { const d = getComputedStyle(document.querySelector("dialog.lcx"));
               return [d.touchAction, d.userSelect || d.webkitUserSelect, d.overscrollBehaviorY,
                       document.documentElement.classList.contains("lcx-open"),
                       getComputedStyle(document.documentElement).overflowY]; })()
    JS
    assert_equal ["none", "none", "none", true, "hidden"], still

    within("dialog.lcx[open]") do
      find("[data-counter-centre]").click
      within(".lcx-sheet") { find("[data-counter-close]").click }
    end
    assert_not page.evaluate_script("document.documentElement.classList.contains('lcx-open')")
  end

  # A phone lying on the table turned sideways keeps the counter as it was: the seats stay where the players are.
  test "a phone turned sideways keeps the counter as it was" do
    user, tournament = counter_player
    sign_in_as(user)
    { 90 => %w[bottom-left top-left top-right bottom-right], 270 => %w[top-right bottom-right bottom-left top-left] }
      .each do |angle, corners|
      page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
      type = angle == 90 ? "landscapePrimary" : "landscapeSecondary"
      page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                      width: 844, height: 390, deviceScaleFactor: 2, mobile: true,
                                      screenOrientation: { type: type, angle: angle })
      visit play_me_path(tournament.slug)
      find("[data-open-clock]").click
      assert_selector "dialog.lcx[open]"
      seen = page.evaluate_script(<<~JS)
        [...document.querySelectorAll(".lcx-q[data-quadrant]")].map((q) => {
          const b = q.getBoundingClientRect(), x = b.left + b.width / 2, y = b.top + b.height / 2;
          return (y < innerHeight / 2 ? "top" : "bottom") + "-" + (x < innerWidth / 2 ? "left" : "right");
        })
      JS
      assert_equal corners, seen, "turned #{angle}°: seats 1 to 4 stay where they were"
      assert_equal "92px", page.evaluate_script("getComputedStyle(document.querySelector('.lcx-life')).fontSize")
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  # Owner, 2026-12-09: from the centre the table chooses where seat 1 sits; the others follow to its left (clockwise
  # on the screen), the lives stay with their players and the choice stays on the phone. Once chosen, the sheet goes
  # back to the counter and afterwards shows only a small Change seats line.
  test "the centre chooses where seat 1 sits and the others follow to its left" do # rubocop:disable Metrics/BlockLength
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click

    within "dialog.lcx[open]" do
      find("[data-quadrant='2'] .lcx-tap-minus").click
      find("[data-counter-centre]").click
      within(".lcx-sheet") do
        assert_no_selector "[data-change-seats]"
        assert_selector "[data-corner='0'][aria-pressed='true']", text: I18n.t("live_counter.seat", number: 1)
        find("[data-corner='3']").click
      end
      assert_no_selector ".lcx-sheet"
    end
    assert_equal %w[bottom-left top-left top-right bottom-right], seat_corners
    assert_selector "[data-quadrant='2'] .lcx-life", text: "39"

    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_equal %w[bottom-left top-left top-right bottom-right], seat_corners, "the choice stays on the phone"
    within "dialog.lcx[open]" do
      find("[data-counter-centre]").click
      within(".lcx-sheet") do
        assert_no_selector "[data-corner]"
        click_button I18n.t("live_counter.change_seats")
        assert_selector "[data-corner='3'][aria-pressed='true']", text: I18n.t("live_counter.seat", number: 1)
        assert_selector "[data-corner='0']", text: I18n.t("live_counter.seat", number: 2)
        find("[data-corner='1']").click
      end
      assert_no_selector ".lcx-sheet"
    end
    assert_equal %w[top-right bottom-right bottom-left top-left], seat_corners
  end

  # A stand-in for the browser's Screen Wake Lock that writes what the counter asks into window.wakeLog.
  FAKE_WAKE_LOCK = <<~JS
    window.wakeLog = [];
    Object.defineProperty(navigator, "wakeLock", { configurable: true, value: {
      request: (type) => {
        window.wakeLog.push("request:" + type);
        const lock = { released: false, addEventListener() {},
          release: () => { lock.released = true; window.wakeLog.push("release"); return Promise.resolve(); } };
        window.wakeLockNow = lock;
        return Promise.resolve(lock);
      } } });
  JS

  private

  # What the counter asked of the wake lock, waiting a moment for its promises.
  def wake_log
    10.times do
      log = page.evaluate_script("window.wakeLog")
      return log if log.present?

      sleep 0.1
    end
    []
  end

  # Where each seat's quadrant shows on the screen, seats 1 to 4.
  def seat_corners
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lcx-q[data-quadrant]")]
        .sort((a, b) => a.dataset.quadrant - b.dataset.quadrant)
        .map((q) => {
          const b = q.getBoundingClientRect(), x = b.left + b.width / 2, y = b.top + b.height / 2;
          return (y < innerHeight / 2 ? "top" : "bottom") + "-" + (x < innerWidth / 2 ? "left" : "right");
        })
    JS
  end

  # A player at table 1 of a running round, signed in by password.
  def counter_player
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    user = first_seat_user(round)
    user.update!(password: "password123")
    [user, tournament]
  end

  def first_seat_user(round)
    round.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
  end
end
