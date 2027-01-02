# frozen_string_literal: true

require "application_system_test_case"

# The live counter (2026-12-05): opened from My table or My round, four lives in seat order clockwise from
# the top left, a round clock for each side of the table (extra time counts down after it) and, from the logo, the menu
# (2026-12-24): turn the table, report the result, Call a judge, Close the clock. The lives stay on
# the device (localStorage, every tab) and a refresh keeps the counter open (2026-12-11); otherwise it opens only
# from its button (leaving the page and coming back does not reopen it) and stays open for its own buttons (judge,
# start clock).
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
      # Two clocks, one facing each side of the table; no judge button on the counter itself.
      assert_selector ".lcx-clock .lcx-clock-time", text: /\A(?:#{minutes - 11}|#{minutes - 10}):\d\d\z/, count: 2
      assert_no_selector "[data-call-judge]"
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
    within "dialog.lcx[open]" do
      assert_selector ".lcx-clock-label", text: /Extra time/i, count: 2
      assert_selector ".lcx-clock-time", text: /\A0[23]:\d\d\z/, count: 2
      assert_no_selector "[data-counter-extra]"
    end
    round.update!(started_at: (minutes + 6).minutes.ago)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_selector "dialog.lcx[open] .lcx-clock-label", text: /Overtime/i, count: 2
    assert_selector "dialog.lcx[open] .lcx-clock-time", text: /\A0[01]:\d\d\z/, count: 2

    # The menu's Close the clock closes the counter: My table is underneath, and it stays closed after a reload.
    close_from_menu
    assert_no_selector "dialog.lcx[open]"
    assert_selector "#my_table [data-table-number]"
    visit play_me_path(tournament.slug)
    assert_no_selector "dialog.lcx[open]"
    find("[data-open-clock]").click

    # Called from the menu, which stays open; the whole table sees it on both clocks.
    open_menu
    assert_difference -> { JudgeCall.count }, 1 do
      find(".lcx-menu [data-call-judge]").click
      assert_selector "dialog.lcx[open] [data-judge-called] .lcx-clock-label", text: /Judge called/i, count: 2
    end
    assert_selector ".lcx-menu .lcx-act-called", text: "Judge called"
    assert_no_selector ".lcx-menu [data-call-judge]"

    report("won", "I won", "Yes, I won")
    assert_no_selector "dialog.lcx[open]"
    assert_selector "[data-report-status]", text: /finished/i
    assert_predicate pod.reload, :finished?

    # Nothing left to report: the centre still opens the menu, with Close the clock.
    find("[data-open-clock]").click
    open_menu
    assert_no_selector ".lcx-menu [data-report]"
    find("[data-counter-close]").click
    assert_no_selector "dialog.lcx[open]"
    assert_selector "#my_table [data-table-number]"
  end

  # A refresh must never lose the lives, and the counter stays open after it; the lives are the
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

  test "a fourth player who sits down at a table of three takes no lives from the three" do
    tournament = TournamentBuilder.build(players: 7, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 10.minutes.ago)
    pod = round.pods.find { |table| table.seatings.size == 3 }
    user = pod.seatings.min_by(&:order).event_participant.player.user
    user.update!(password: "password123")
    late = tournament.event_participants.create!(player_name: "Atrasado", accepted_terms: true)

    use_phone_viewport
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    within("dialog.lcx[open]") { 3.times { find("[data-quadrant='2'] .lcx-tap-minus").click } }
    Tournaments::LateSeat.call(participant: late, pod_id: pod.id, by: users(:organizer_user))
    draw_again

    within "#my_table[data-drawn-again] dialog.lcx[open]" do
      assert_selector "[data-quadrant='2'] .lcx-life", text: "37"
      assert_selector "[data-quadrant='4'] .lcx-life", text: "40"
    end
  end

  # The phone's screen must not lock while the counter is open (Screen Wake Lock), asked again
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

    close_from_menu
    assert_no_selector "dialog.lcx[open]"
    assert_includes wake_log, "release"
  end

  # Leaving My table with the counter open (the phone's back gesture, a link) must not bring the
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
      # Both sides of the table reach the button.
      assert_selector "[data-counter-start]", count: 2
      find("[data-quadrant='4'] .lcx-tap-minus").click
      all("[data-counter-start]").last.click
    end

    within "dialog.lcx[open]" do
      assert_selector "[data-quadrant='4'] .lcx-life", text: "39"
      assert_no_selector "[data-counter-start]"
      assert_selector "[data-counter-clock] .lcx-clock-time", text: format("%02d:", league.round_minutes - 1)
    end
    assert table.reload.pod.clock_started_at

    open_menu
    assert_selector ".lcx-menu [data-call-judge]"
    report("won", I18n.t("leagues.tables.i_won"), "Yes, I won")
    assert_text I18n.t("leagues.tables.notices.reported")
    assert_predicate table.reload.pod, :finished?
  end

  # The life sits exactly in the middle of its quadrant, whatever its digits, and touches nothing:
  # not the name over it, not the − and +, not the clocks (2026-12-09: the change, −3 or +1, centred under it and inside
  # the quadrant, which never scrolls). There is no × to close by mistake: the counter closes only from its centre mark.
  test "the numbers sit in the very middle and touch nothing, on a phone and on a computer" do # rubocop:disable Metrics/BlockLength
    user, tournament = counter_player
    tournament.update!(show_commanders_in_standings: true)
    tournament.event_participants.find_each { |seated| seated.update!(commander: "Najeela, the Blade-Blossom") }
    sign_in_as(user)
    lives = [42, 7, 132, -29, 1042]
    [[320, 568], [390, 844], nil].each do |phone|
      if phone
        use_phone_viewport(width: phone.first, height: phone.last)
      else
        page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
      end
      visit play_me_path(tournament.slug)
      find("[data-open-clock]").click
      assert_no_selector ".lcx-close"
      lives.each do |life|
        all_lives(life)
        (1..4).each { |seat| find("[data-quadrant='#{seat}'] .lcx-tap-minus").click }
        page.evaluate_script(SPOTS).each do |spot|
          where = "#{phone || 'computer'}, life #{life}, seat #{spot['seat']}: #{spot.inspect}"
          assert_operator spot["off"], :<, 0.5, where
          assert_operator spot["nearest"], :>, 0, where
          assert_operator spot["change"], :>, 0, where
          assert_equal 0, spot["scroll"], where
        end
      end
    end
    close_from_menu
    assert_no_selector "dialog.lcx[open]"
  end

  # On a phone only a band in the middle of each quadrant took the tap (2026-12-24): the turned seat kept the sizes of
  # an unturned one. Every point counts now, up to the centre's own controls: the half nearer the player's left (the −)
  # takes one, the other (the +) gives one.
  test "on a phone a tap anywhere in a quadrant changes its life" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_selector "dialog.lcx[open]"

    wrong = page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".lcx-q[data-quadrant]")].flatMap((q) => {
        const b = q.getBoundingClientRect(), minusOnTop = b.left < 10, out = [];
        for (let x = b.left + 3; x < b.right; x += 12) for (let y = b.top + 3; y < b.bottom; y += 12) {
          const hit = document.elementFromPoint(x, y), up = y < b.top + b.height / 2 - 2, down = y > b.top + b.height / 2 + 2;
          if (hit.closest(".lcx-center") || !(up || down)) continue;
          if (!hit.matches(up === minusOnTop ? ".lcx-tap-minus" : ".lcx-tap-plus") || !q.contains(hit)) out.push([q.dataset.quadrant, x, y]);
        }
        return out;
      })
    JS
    assert_empty wrong, "points where a tap does nothing, or the opposite"

    # Seat 1 sits top left: the top edge is its left, the bottom of its quadrant its right.
    [[8, 8], [8, 8], [180, 12], [20, 410]].each { |point| tap_at(*point) }
    assert_selector "[data-quadrant='1'] .lcx-life", text: "38"
  end

  # With long commander names the left column grew and the right-hand lives were cut off.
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

  # The counter stays completely still on a phone: taps never scroll, zoom, bounce or select it,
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

    close_from_menu
    assert_no_selector "dialog.lcx[open]"
    assert_not page.evaluate_script("document.documentElement.classList.contains('lcx-open')")
  end

  # A phone lying on the table turned sideways keeps the counter as it was: the seats stay where the players are.
  test "a phone turned sideways keeps the counter as it was" do # rubocop:disable Metrics/BlockLength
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
      assert(page.evaluate_script(SPOTS).all? { |spot| spot["off"] < 0.5 && spot["nearest"].positive? })
      # The menu lies as the counter does: a turn puts seat 1 where seat 2 was.
      open_menu
      find("[data-turn-table='1']", match: :first).click
      assert_equal corners.rotate, seat_corners
      find("[data-turn-table='-1']", match: :first).click
      find("[data-counter-back]").click
      assert_no_selector ".lcx-menu"
      assert_equal corners, seat_corners
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  # The menu is the table (2026-12-24): turning it turns the players together, clockwise order kept, the
  # lives stay with their players and the choice stays on the phone. By a finger on the ring or on a card, by its arrows
  # and by the keyboard.
  test "turning the table in the menu moves the four players together" do # rubocop:disable Metrics/BlockLength
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    find("[data-quadrant='2'] .lcx-tap-minus").click
    assert_equal %w[top-left top-right bottom-right bottom-left], seat_corners

    open_menu
    dial = find(".lcx-dial")
    assert_equal "#{user.name}: top left", dial["aria-valuetext"]
    find("[data-turn-table='1']", match: :first).click
    assert_equal "2", dial["aria-valuenow"]
    assert_equal %w[top-right bottom-right bottom-left top-left], seat_corners
    dial.send_keys(:arrow_right)
    assert_equal "3", dial["aria-valuenow"]
    dial.send_keys(:arrow_left, :arrow_left, :arrow_left)
    assert_equal "4", dial["aria-valuenow"]
    assert_equal %w[bottom-left top-left top-right bottom-right], seat_corners

    # A quarter of a turn on the ring, then the same back on a card.
    drag([195, 280], [260, 295], [310, 340], [335, 422])
    assert_equal "1", dial["aria-valuenow"]
    drag([330, 180], [195, 150], [60, 180])
    assert_equal "4", dial["aria-valuenow"]
    assert_selector ".lcx-menu", visible: :visible

    find("[data-counter-back]").click
    assert_no_selector ".lcx-menu"
    assert_selector "[data-quadrant='2'] .lcx-life", text: "39"
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    assert_equal %w[bottom-left top-left top-right bottom-right], seat_corners, "the choice stays on the phone"
  end

  # Back, the mark again, a tap beside the ring and Escape go back to the counter; only then does Escape close it.
  test "the ways out of the menu, and the counter underneath is out of reach while it is open" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click

    [-> { find("[data-counter-back]").click }, -> { find("[data-counter-centre]").click },
     -> { tap_at(24, 320) }, -> { page.driver.browser.action.send_keys(:escape).perform }].each do |way_out|
      open_menu
      assert page.evaluate_script("document.querySelector('.lcx-grid').inert")
      assert page.evaluate_script("document.activeElement.matches('.lcx-dial')")
      way_out.call
      assert_no_selector ".lcx-menu"
      assert_selector "[data-counter-centre][aria-expanded='false']"
      assert_not page.evaluate_script("document.querySelector('.lcx-grid').inert")
      assert_selector "dialog.lcx[open]"
    end
    assert_equal(%w[40 40 40 40], all(".lcx-life").map(&:text))
    page.driver.browser.action.send_keys(:escape).perform
    assert_no_selector "dialog.lcx[open]"
  end

  # The first touch asks; the other button, a tap elsewhere or two hurried touches report nothing.
  test "a result needs a second touch" do
    user, tournament = counter_player
    tournament.update!(result_confirmation: "one", self_report_enabled: true)
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    open_menu

    find("[data-report='won']").click
    assert_selector "[data-report='won'][data-asked]", text: "Yes, I won"
    find("[data-report='draw']", text: "Cancel").click
    assert_no_selector "[data-asked]"
    results = Result.count
    find("[data-report='draw']").double_click
    assert_selector "[data-report='draw'][data-asked]", text: "Yes, a draw"
    page.driver.browser.action.send_keys(:escape).perform
    assert_no_selector "[data-asked]"
    assert_selector ".lcx-menu"
    assert_equal results, Result.count

    # Reported and waiting for a tablemate: the counter closes on My table, and its menu has no result any more.
    report("draw", "Draw", "Yes, a draw")
    assert_no_selector "dialog.lcx[open]"
    assert_no_selector "[data-report-buttons]"
    find("[data-open-clock]").click
    open_menu
    assert_no_selector ".lcx-menu [data-report]"
    assert_selector ".lcx-menu [data-call-judge]"
  end

  # Between the two touches a tablemate reports, and the results are gone: what comes in their place sends nothing (Call
  # a judge was there), and the menu says why.
  test "a tablemate's result under the finger calls no judge" do
    user, tournament = counter_player
    tournament.update!(result_confirmation: "none", self_report_enabled: true)
    pod = tournament.rounds.first.pods.order(:number).first
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    open_menu
    spot = middle_of(".lcx-menu [data-report='won']")
    tap_at(*spot)
    assert_selector "[data-report='won'][data-asked]"
    other = pod.seatings.order(:order).second.event_participant
    Results::Report.call(pod: pod, participant: other, type: "Win", winner: other)
    draw_again
    assert_selector "[data-drawn-again] .lcx-menu .lcx-rim-top", text: "Result reported"
    2.times do
      tap_at(*spot)
      sleep 0.7
    end
    assert_selector ".lcx-menu .lcx-rim-bottom [data-call-judge]"
    assert_no_selector "[data-judge-called]"
    assert_equal 0, JudgeCall.count
  end

  # On a slow network: the plate says it is on its way, Cancel is gone, more touches send nothing more, and one that
  # comes as the counter closes does not press the page underneath (the logo lies there: it led to Home).
  test "a result on its way cannot be cancelled or sent twice, and the page underneath takes no touch" do # rubocop:disable Metrics/BlockLength
    user, tournament = counter_player
    tournament.update!(result_confirmation: "none", self_report_enabled: true)
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    open_menu
    won = middle_of(".lcx-menu [data-report='won']")
    cancel = middle_of(".lcx-menu [data-report='draw']")
    page.execute_script(<<~JS, *won)
      const [x, y] = arguments;
      window.sent = 0;
      window.pressed = null;
      document.addEventListener("turbo:submit-start", () => { window.sent += 1; });
      document.addEventListener("turbo:before-fetch-request", (event) => {
        event.preventDefault();
        window.answer = event.detail.resume;
      }, { once: true });
      document.querySelector("dialog.lcx").addEventListener("close", () => setTimeout(() => {
        const under = document.elementFromPoint(x, y);
        under.addEventListener("click", () => { window.pressed = "taken"; });
        under.click();
        window.pressed ||= "nothing";
      }, 100));
    JS
    tap_at(*won)
    sleep 0.5
    tap_at(*won)
    assert_selector ".lcx-rim-top[aria-busy='true'] [data-asked]", text: "Yes, I won"
    assert_no_text(/Cancel/i)
    tap_at(*cancel)
    assert page.evaluate_script("document.querySelector('.lcx-menu [data-report=won]').matches('[data-asked]')")
    2.times { tap_at(*won) }
    assert_selector ".lcx-rim-top[aria-busy='true'] [data-asked]", text: "Yes, I won"
    page.execute_script("window.answer()")
    assert_selector "[data-report-status]", text: /finished/i
    assert_no_selector "dialog.lcx[open]"
    sleep 0.2
    assert_equal [1, "nothing"], page.evaluate_script("[window.sent, window.pressed]")
    assert_current_path play_me_path(tournament.slug)
  end

  test "a result that does not get through can be sent again" do
    user, tournament = counter_player
    tournament.update!(result_confirmation: "none", self_report_enabled: true)
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    open_menu
    # The answer of a request that failed, as Turbo tells it.
    page.execute_script(<<~JS)
      document.addEventListener("turbo:submit-start", (event) => {
        event.detail.formSubmission.stop();
        event.target.dispatchEvent(new CustomEvent("turbo:submit-end", { bubbles: true, detail: { success: false } }));
      }, { once: true });
    JS
    touch_twice("won", "I won", "Yes, I won")
    assert_no_selector ".lcx-menu [aria-busy]"
    assert_selector "dialog.lcx[open] [data-report='draw']", text: "Draw"
    report("won", "I won", "Yes, I won")
    assert_selector "[data-report-status]", text: /finished/i
  end

  # The broadcast of one's own judge call may draw the table again before the answer comes, and the answer may lead to
  # another address of the same page (opened from a link with something after it).
  test "calling a judge keeps the counter and its menu open whichever comes first" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug, from: "link")
    page.execute_script("window.asServed = document.querySelector('#my_table').outerHTML")
    find("[data-open-clock]").click
    open_menu
    page.execute_script(<<~JS)
      document.addEventListener("turbo:before-fetch-response", () => {
        document.querySelector("#my_table").outerHTML = window.asServed;
      }, { once: true });
    JS
    find(".lcx-menu [data-call-judge]").click
    assert_selector ".lcx-menu .lcx-act-called"
    assert_selector "dialog.lcx[open] .lcx-menu [data-counter-back]"

    page.execute_script("Turbo.visit(#{play_pairings_path(tournament.slug).to_json})")
    assert_selector "[data-pairing-table]"
    page.go_back
    assert_selector "#my_table [data-table-number]"
    assert_no_selector "dialog.lcx[open]"
  end

  # Another tab of the phone turned the table: this one's counter and its open menu follow.
  test "a table turned in another tab turns here too" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    all_lives(40, start: 1)
    assert_equal %w[top-right bottom-right bottom-left top-left], seat_corners
    open_menu
    assert_equal "2", find(".lcx-dial")["aria-valuenow"]
    all_lives(40, start: 2)
    assert_equal "3", find(".lcx-dial")["aria-valuenow"]
    find("[data-counter-back]").click
    assert_no_selector ".lcx-menu"
    assert_equal %w[bottom-right bottom-left top-left top-right], seat_corners
  end

  # A league page is refreshed in place for everyone at each change: an open counter shows it, menu open or not.
  test "an open counter of a league follows what the others do" do # rubocop:disable Metrics/BlockLength
    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    league.update!(result_confirmation: "one")
    players = league.event_participants.order(:created_at).to_a
    user = User.create!(name: players[0].name, email_address: "counter-#{SecureRandom.hex(4)}@example.com",
                        password: "password123", confirmed_at: Time.current)
    players[0].update!(player: user.player)
    pod = LeagueBuilder.fill_table!(league, players.map(&:reload))
    pod.update!(clock_started_at: nil)
    refresh = -> { Turbo::StreamsChannel.broadcast_refresh_to(league, :tables) }

    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit league_path(league, tab: "mine")
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    within("[data-league-counter]") { find("[data-open-clock]").click }
    find("[data-quadrant='1'] .lcx-tap-minus").click
    open_menu

    pod.update!(clock_started_at: 1.minute.ago)
    JudgeCalls::Open.call(event: league, pod: pod, participant: players[1], reason: "x")
    refresh.call
    assert_selector "dialog.lcx[open] [data-judge-called] .lcx-clock-label", text: /Judge called/i, count: 2
    assert_selector ".lcx-menu .lcx-act-called"
    assert_no_selector "[data-counter-start]"
    find("[data-counter-back]").click
    assert_no_selector ".lcx-menu"

    JudgeCall.where(pod: pod).find_each { |call| call.update!(status: "closed") }
    pod.update!(extra_time: 5)
    refresh.call
    assert_no_selector "[data-judge-called]"
    assert_selector "dialog.lcx[open] [data-counter-extra]", text: "+5 min", count: 2

    # Two changes close together once took the second for the player leaving.
    refresh.call
    sleep 0.25
    refresh.call
    sleep 1
    assert_selector "dialog.lcx[open] [data-quadrant='1'] .lcx-life", text: "39"
    open_menu
    assert_selector ".lcx-menu [data-call-judge]"

    # The game ends elsewhere: the counter goes with its table, and the page is free.
    Leagues::Tables::Report.call(table: LeagueTable.find_by!(pod_id: pod.id), participant: players[1], result: "win")
    refresh.call
    assert_selector ".lcx-menu .lcx-rim-top", text: "Result reported"
    assert_no_selector ".lcx-menu [data-report]"
    Results::Confirm.call(pod: pod.reload, participant: players[2])
    refresh.call
    assert_no_selector "dialog.lcx"
    assert_not page.evaluate_script("document.documentElement.classList.contains('lcx-open')")
  end

  # The words are longer in Portuguese and Spanish: the clocks stay clear of the seats' − and +, and in the menu Start
  # round stays clear of the words along the ring.
  test "nothing touches in the other languages either" do
    user, tournament = counter_player
    tournament.rounds.first.update!(started_at: 1.day.ago)
    sign_in_as(user)
    sizes = [[320, 568], [375, 553], [390, 664], [390, 844]]
    %i[pt es].product(sizes).each do |locale, (width, height)|
      use_phone_viewport(width: width, height: height)
      visit play_me_path(tournament.slug, locale: locale)
      find("[data-open-clock]").click
      assert_selector ".lcx-clock-label", text: /overtime/i, count: 2
      page.evaluate_script(SPOTS).each do |spot|
        assert_operator spot["nearest"], :>, 0, "#{locale} #{width}x#{height}: #{spot.inspect}"
      end
    end

    league = LeagueBuilder.build(players: 4, organizer: users(:organizer_user).event_organizer)
    players = league.event_participants.order(:created_at).to_a
    players[0].update!(player: user.player)
    LeagueBuilder.fill_table!(league, players.map(&:reload)).update!(clock_started_at: nil)
    %i[en pt es].product(sizes).each do |locale, (width, height)|
      use_phone_viewport(width: width, height: height)
      visit league_path(league, tab: "mine", locale: locale)
      within("[data-league-counter]") { find("[data-open-clock]").click }
      open_menu
      assert_equal 0, page.evaluate_script(LETTERS_UNDER_START), "#{locale} #{width}x#{height}: letters covered"
    end
  end

  # Someone else's change (a tablemate's judge call, extra time) draws the table again under the finger.
  test "the open menu goes on when the table is drawn again" do
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    open_menu
    find("[data-turn-table='1']", match: :first).click
    draw_again
    assert_selector "[data-drawn-again] dialog.lcx[open] .lcx-menu [data-counter-back]"
    assert page.evaluate_script("document.querySelector('dialog.lcx').matches(':modal')")
    assert_equal "2", find(".lcx-dial")["aria-valuenow"]
    find("[data-counter-back]").click
    assert_no_selector ".lcx-menu"
    assert_equal %w[top-right bottom-right bottom-left top-left], seat_corners
  end

  # With reduced motion the menu is simply there, and gone.
  test "without motion the menu opens, turns and closes at once" do # rubocop:disable Metrics/BlockLength
    user, tournament = counter_player
    use_phone_viewport(width: 390, height: 844)
    reduced = { name: "prefers-reduced-motion", value: "reduce" }
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [reduced])
    sign_in_as(user)
    visit play_me_path(tournament.slug)
    find("[data-open-clock]").click
    states = page.evaluate_script(<<~JS)
      (() => {
        const mark = document.querySelector(".lcx-mark"), menu = document.querySelector(".lcx-menu"), seen = [];
        mark.click(); seen.push([menu.hidden, menu.style.opacity]);
        document.querySelector("[data-turn-table='1']").click(); seen.push(document.querySelector(".lcx-knurl").style.transform);
        mark.click(); seen.push(menu.hidden);
        return seen;
      })()
    JS
    assert_equal [[false, "1"], "rotate(90deg)", true], states

    # The page is refreshed while a finger turns the table: it still ends on a place, not where the finger was.
    open_menu
    hold = page.driver.browser.action.move_to_location(60, 350).click_and_hold.move_to_location(80, 320)
    hold.move_to_location(110, 300).perform
    assert_not_equal "rotate(90deg)", page.evaluate_script("document.querySelector('.lcx-knurl').style.transform")
    page.execute_script("document.dispatchEvent(new CustomEvent('turbo:morph'))")
    page.driver.browser.action.release.perform
    assert_equal "rotate(90deg)", page.evaluate_script("document.querySelector('.lcx-knurl').style.transform")
  ensure
    page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", features: [])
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

  # For each seat: how far the life is from the middle of its quadrant, its distance to the nearest thing beside it (and
  # of the name to the − and + and to the centre), and the change's to the name, the number and the quadrant's edge.
  SPOTS = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect(), middle = (b) => [b.left + b.width / 2, b.top + b.height / 2];
      const gap = (a, b) => Math.max(a.left - b.right, b.left - a.right, a.top - b.bottom, b.top - a.bottom);
      const centre = [...document.querySelectorAll(".lcx-clock, .lcx-mark .gsm")].map(box).filter((b) => b.width);
      return [...document.querySelectorAll(".lcx-q[data-quadrant]")].map((q) => {
        const at = (s) => box(q.querySelector(s)), [qx, qy] = middle(box(q)), [x, y] = middle(at(".lcx-life")), who = at(".lcx-who");
        const marks = [...q.querySelectorAll(".lcx-pm")].map((el) => { const r = document.createRange(); r.selectNodeContents(el); return box(r); });
        const life = at(".lcx-life"), delta = at(".lcx-delta"), edge = box(q);
        return { seat: q.dataset.quadrant, off: Math.hypot(x - qx, y - qy), scroll: q.scrollLeft + q.scrollTop,
          nearest: Math.min(gap(life, who), ...[...marks, ...centre].flatMap((b) => [gap(life, b), gap(who, b)]), ...marks.flatMap((m) => centre.map((b) => gap(m, b)))),
          change: Math.min(gap(delta, who), ...marks.map((b) => gap(delta, b)), delta.left - edge.left, edge.right - delta.right, delta.top - edge.top, edge.bottom - delta.bottom) };
      });
    })()
  JS

  # In the menu: how many letters of "Turn the table" lie under a Start round button.
  LETTERS_UNDER_START = <<~JS
    (() => {
      const buttons = [...document.querySelectorAll(".lcx-start")].map((el) => el.getBoundingClientRect());
      return [...document.querySelectorAll(".lcx-arcs text")].filter((el) => getComputedStyle(el).display !== "none").flatMap((el) => {
        const words = el.querySelector("textPath"), onScreen = el.ownerSVGElement.getScreenCTM(), high = parseFloat(getComputedStyle(el).fontSize) * 0.7;
        return [...words.textContent].map((letter, i) => {
          const turn = (words.getRotationOfChar(i) * Math.PI) / 180, ends = [words.getStartPositionOfChar(i), words.getEndPositionOfChar(i)];
          const corners = ends.flatMap((p) => [p, { x: p.x + Math.sin(turn) * high, y: p.y - Math.cos(turn) * high }])
            .map((p) => new DOMPoint(p.x, p.y).matrixTransform(onScreen));
          return letter !== " " && buttons.some((b) => corners.some((p) => p.x > b.left && p.x < b.right && p.y > b.top && p.y < b.bottom));
        });
      }).filter(Boolean).length;
    })()
  JS

  private

  def open_menu
    find("dialog.lcx[open] [data-counter-centre]").click
    assert_selector ".lcx-menu [data-counter-close]"
    # The ring's arrows come last: the menu stands.
    assert_selector ".lcx-turn svg", minimum: 4
  end

  def close_from_menu
    open_menu
    find(".lcx-menu [data-counter-close]").click
  end

  # A result sent from the menu: the counter closes, and the page takes no touch for a moment.
  def report(kind, label, question)
    touch_twice(kind, label, question)
    assert_no_selector "dialog.lcx[open]"
    sleep 0.7
  end

  # Both touches of a result, not hurried.
  def touch_twice(kind, label, question)
    find(".lcx-menu [data-report='#{kind}']", text: label).click
    asked = find(".lcx-menu [data-report='#{kind}'][data-asked]", text: question)
    sleep 0.5
    asked.click
  end

  def tap_at(left, top)
    page.driver.browser.action.move_to_location(left, top).click.perform
  end

  def middle_of(selector)
    page.evaluate_script(<<~JS, selector)
      (() => { const b = document.querySelector(arguments[0]).getBoundingClientRect();
               return [Math.round(b.left + b.width / 2), Math.round(b.top + b.height / 2)]; })()
    JS
  end

  # The table as the server draws it now, put in the place of the one on the page, as its broadcast does.
  def draw_again
    page.execute_script(<<~JS)
      fetch(location.href).then((answer) => answer.text()).then((text) => {
        const fresh = new DOMParser().parseFromString(text, "text/html").querySelector("#my_table");
        fresh.dataset.drawnAgain = "";
        document.querySelector("#my_table").outerHTML = fresh.outerHTML;
      });
    JS
  end

  def drag(from, *path)
    action = page.driver.browser.action.move_to_location(*from).click_and_hold
    path.each { |point| action.move_to_location(*point) }
    action.release.perform
  end

  # Every seat at this life and seat 1 at this corner, as another tab of the phone would say it.
  def all_lives(life, start: 0)
    page.execute_script(<<~JS, life, start)
      const key = "live-counter:" + document.querySelector("[data-controller='live-counter']").dataset.liveCounterKeyValue;
      localStorage.setItem(key, JSON.stringify({ start: arguments[1], lives: Array(4).fill(arguments[0]), at: Date.now() }));
      window.dispatchEvent(new StorageEvent("storage", { key }));
    JS
  end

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
