# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone held sideways, 2026-12-23 (a tablet can be the same width): the league's tabs and the player's own
# line ran off the screen, and since the page never slides sideways nobody could reach them. Every word, link and
# button of these pages stays inside the screen, or inside a box that a finger can drag, or ends in an ellipsis there.
class SidewaysPhoneTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  SCREENS = [[640, 360], [667, 375], [734, 343], [750, 342], [844, 390], [932, 430], [768, 1024], [820, 1180],
             [1024, 768], [1180, 820]].freeze
  LOCALES = %w[en pt es].freeze

  OUT = <<~JS
    [...document.querySelectorAll("main *, .event-tabs, .event-tabs *, .evhead *")].filter((el) => {
      if (!el.matches("a, button, input:not([type=hidden]), select") && ![...el.childNodes].some((n) => n.nodeType === 3 && n.data.trim())) return false;
      if (!el.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return false;
      if (el.closest("[aria-hidden=true], .sr-only, .feat-row")) return false;
      const box = el.getBoundingClientRect();
      if (box.width < 2 || (box.right <= document.documentElement.clientWidth + 1 && box.left >= -1)) return false;
      for (let up = el; up && up !== document.body; up = up.parentElement) {
        const over = getComputedStyle(up).overflowX;
        if (getComputedStyle(up).textOverflow === "ellipsis" && up.getBoundingClientRect().right <= document.documentElement.clientWidth + 1) return false;
        if (/auto|scroll/.test(over) && up.scrollWidth > up.clientWidth + 1) return false;
      }
      return true;
    }).map((el) => (el.innerText || el.className).trim().slice(0, 40))
  JS

  ROW = <<~JS
    (() => { const row = document.querySelector(".event-tabs"), links = [...row.querySelectorAll(":scope > a")];
             return { lines: new Set(links.map((a) => Math.round(a.getBoundingClientRect().top))).size,
                      dragged: row.scrollWidth - row.clientWidth,
                      tall: links.filter((a) => a.querySelector("span").getBoundingClientRect().height > 26).length }; })()
  JS

  setup do
    @organizer = event_organizers(:standard_organizer)
    users(:player_one).update!(name: "Maximiliano Albuquerque Vasconcelos")
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "a league's tabs and the player's line are all on the screen, on one line" do
    league = LeagueBuilder.build(players: 5, organizer: @organizer, state: :registration_open,
                                 name: "Liga Teste Lisboa", start_time: 10.days.from_now, end_time: 40.days.from_now)
    seat_me(league)
    sign_in_as(users(:player_one))

    each_screen(->(locale) { league_path(league.slug, locale: locale) }) do |where|
      assert_selector "[data-league-me] [data-league-rank]"
      assert_one_line(where)
    end
  end

  test "a tournament's tabs, name and the player's line are all on the screen" do
    event = TournamentBuilder.build(players: 8, organizer: @organizer)
    event.update!(name: "Weatherlight Games & Collectibles Invitational #2")
    seat_me(event)
    event.rounds.create!(type: SwissRound, number: 1).update!(published: true)
    sign_in_as(users(:player_one))

    each_screen(->(locale) { play_pairings_path(event.slug, locale: locale) }) do |where|
      assert_selector "[data-me-place]"
      assert_one_line(where)
    end
  end

  test "a circuit's points are always in sight" do
    circuit = Circuit.create!(name: "Circuito Nacional de cEDH de Portugal", event_organizer: @organizer)
    TournamentBuilder.build(players: 8, organizer: @organizer, state: :finished).tap do |event|
      event.event_participants.order(:created_at).each.with_index(1) do |entry, place|
        entry.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
      end
      seat_me(event)
      event.update_column(:circuit_id, circuit.id) # rubocop:disable Rails/SkipsModelValidations
    end
    Circuits::UpdateStandingsJob.perform_now(circuit)

    each_screen(->(locale) { circuit_path(circuit, locale: locale) }) do |where|
      inside = page.evaluate_script(<<~JS)
        (() => { const box = document.querySelector(".cx-board .overflow-x-auto").getBoundingClientRect();
                 return [...document.querySelectorAll(".cx-board tr > :last-child")].every((cell) => cell.getBoundingClientRect().right <= box.right + 1); })()
      JS
      assert inside, "the points leave the standings' box at #{where}"
    end
  end

  test "a long organizer name leaves the event page and the league page on the screen" do
    @organizer.update!(name: "Associação Portuguesa de Jogadores de Commander Competitivo de Lisboa")
    event = TournamentBuilder.build(players: 8, organizer: @organizer, state: :registration_open)
    league = LeagueBuilder.build(players: 5, organizer: @organizer, state: :registration_open,
                                 name: "Liga Teste Lisboa", start_time: 10.days.from_now, end_time: 40.days.from_now)

    each_screen(->(locale) { play_event_path(event.slug, locale: locale) }) { assert_selector "[data-about]" }
    each_screen(->(locale) { league_path(league.slug, locale: locale) }) { assert_selector "[data-about]" }
  end

  test "a ticket shows its whole date" do
    event = TournamentBuilder.build(players: 12, organizer: @organizer, state: :registration_open)
    event.update!(maximum_participants: 128, start_time: 20.days.from_now, end_time: 21.days.from_now)

    each_screen(->(locale) { events_path(locale: locale, view: "grid") }) do |where|
      assert_selector ".lp-evl-dense [data-ticket-date]"
      cut = page.evaluate_script(<<~JS)
        [...document.querySelectorAll(".lp-evl-dense [data-ticket-date] .truncate")].filter((el) => el.scrollWidth > el.clientWidth).map((el) => el.innerText)
      JS
      assert_empty cut, "the date is cut at #{where}"
    end
  end

  private

  def seat_me(event)
    event.event_participants.order(:created_at).first.update_columns(player_id: users(:player_one).player.id) # rubocop:disable Rails/SkipsModelValidations
  end

  def assert_one_line(where)
    row = page.evaluate_script(ROW)
    assert_equal({ "lines" => 1, "dragged" => 0, "tall" => 0 }, row, "the tabs at #{where}")
  end

  def each_screen(path)
    LOCALES.each do |locale|
      visit path.call(locale)
      SCREENS.each do |width, height|
        page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                        width: width, height: height, deviceScaleFactor: 1, mobile: true)
        where = "#{width} x #{height} (#{locale})"
        assert_empty page.evaluate_script(OUT), "off the screen at #{where}"
        yield where
      end
    end
  end
end
