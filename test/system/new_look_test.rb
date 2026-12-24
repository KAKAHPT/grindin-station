# frozen_string_literal: true

require "application_system_test_case"

# The new look of every page (owner's picks, 2026-12-12, mockup public/zz-look.html): colours and boxes only. Each
# group of pages (an event's own pages, circuits, the lists) has its picks, read from <body data-look>.
class NewLookTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  GLASS = "rgba(30, 34, 39, 0.82)"
  BUTTON_GLASS = "rgba(255, 255, 255, 0.06)"

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "the lists wear the glass boxes and an event's page the lined boxes" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit events_path
    assert_selector "body[data-look=list]"
    ticket = "[data-upcoming-event='#{tournament.slug}']"
    assert_equal GLASS, style_of(ticket, "backgroundColor"), "a ticket is the glass grey"
    assert_equal "rgb(24, 27, 31)", style_of("body", "backgroundColor"),
                 "the page ground, under its dark glass (2026-12-18)"

    visit play_event_path(tournament.slug)
    assert_selector "body[data-look=event]"
    assert_equal "rgba(28, 32, 37, 0.8)", style_of("[data-about]", "backgroundColor")
    assert_equal "rgb(255, 255, 255)", style_of("[data-about] dl dt", "color"), "About labels are white"
    assert_equal "700", style_of("[data-about] dl dt", "fontWeight"), "and bold"
    assert_equal "rgb(255, 255, 255)", style_of("[data-about] .card-title, [data-about].card > .card-title", "color"),
                 "the boxes' small titles are white too (owner, 2026-12-24)"
  end

  test "a secondary button is dark glass" do
    tournament = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_event_path(tournament.slug)
    glass = page.evaluate_script(<<~JS)
      (() => { const b = [...document.querySelectorAll(".btn-secondary")].find((el) => !el.closest(".lp-evr-stub, .me-acts, [data-topbar]"));
               return b && getComputedStyle(b).backgroundColor; })()
    JS
    assert_equal BUTTON_GLASS, glass
  end

  test "pages outside the three groups have no look of their own" do
    visit root_path
    assert_no_selector "body[data-look]"
  end

  test "a league's header says its state and format and its boxes are the event's" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    visit league_path(league)
    assert_selector "body[data-look=event]"
    assert_selector ".evhead-eyebrow", text: %r{\APlaying · Commander / cEDH\z}i
  end

  test "Players ranked fits its tile on a phone, in Spanish at 360 px too" do
    circuit = circuits(:standard_circuit)
    Tournament.create!(name: "Stage 1", event_organizer: event_organizers(:standard_organizer), circuit: circuit,
                       state: :finished, start_time: 3.weeks.ago, end_time: 3.weeks.ago)
    use_phone_viewport(width: 360, height: 780)
    visit circuit_path(circuit, locale: "es")
    assert_selector "body[data-look=circuit]"
    assert_selector "[data-circuit-points] .cx-tile span", text: /\AJugadores clasificados\z/i

    over = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-circuit-points] .cx-stats > .cx-tile")].filter((tile) =>
        [...tile.querySelectorAll("span")].some((s) => s.getBoundingClientRect().right > tile.getBoundingClientRect().right + 1)
      ).length
    JS
    assert_equal 0, over, "a tile's label runs past its tile"
    assert_equal 360, page.evaluate_script("document.documentElement.scrollWidth"), "the page scrolls sideways"
  end

  # Owner on a phone, 2026-12-21 (option A): the close button is only a white ×, no circle.
  test "the player path closes with a plain white ×, the glass switch and a white Moxfield button" do
    tournament = finished_tournament
    winner = tournament.rounds.sole.pods.find_by!(number: 1).seatings.order(:order).first.event_participant
    winner.update_columns(decklist: "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", # rubocop:disable Rails/SkipsModelValidations
                          deck_snapshot: decks(:four_c_p).data, deck_snapshot_at: 2.days.ago)
    visit play_standings_path(tournament.slug)
    click_link winner.name

    dialog = "dialog[data-player-path-dialog][open]"
    assert_selector "#{dialog} h3", text: winner.name
    close = "#{dialog} .path-close"
    assert_equal ["rgba(0, 0, 0, 0)", "rgb(255, 255, 255)"],
                 [style_of(close, "backgroundColor"), style_of(close, "color")]
    assert_equal %w[36px 36px], [style_of(close, "width"), style_of(close, "height")]
    assert_equal "20px", style_of("#{close} svg", "width"), "a larger ×"
    word = "#{close} span".to_json
    word_width = page.evaluate_script("document.querySelector(#{word}).getBoundingClientRect().width")
    assert_equal 1, word_width, "the close button's word is hidden, only the × shows"
    assert_equal GLASS, style_of("#{dialog} .path-sw", "backgroundColor")
    assert_equal "rgb(255, 255, 255)", style_of("#{dialog} label[data-path-tab=games]", "color"),
                 "the chosen half is white"
    find("#{dialog} label[data-path-tab=deck]").click
    moxfield = "#{dialog} .path-deck a.btn-secondary[href*='moxfield.com']"
    assert_selector moxfield
    assert_equal ["rgb(255, 255, 255)", "rgb(17, 17, 17)"],
                 [style_of(moxfield, "backgroundColor"), style_of(moxfield, "color")]
  end

  test "the social feed is a centred 880 px column" do
    visit feed_path
    width, left, right = page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector(".feed-col").getBoundingClientRect();
               return [r.width, r.left, document.documentElement.clientWidth - r.right].map(Math.round); })()
    JS
    assert_equal 880, width
    assert_in_delta left, right, 2, "the column is centred"
  end

  test "the Metagame tab's commanders are lines on glass" do
    tournament = finished_tournament
    visit play_metagame_path(tournament.slug)
    find("[data-meta-tabs] a[data-panel=commanders]").click
    assert_selector "[data-meta-panel=commanders]", visible: :visible
    assert_equal GLASS, style_of(".mg-jump", "backgroundColor")
  end

  private

  # Owner, 2026-12-12: the side panels were too light beside the new boxes; the filters' drawer on a computer is the
  # same dark glass as the tabs menu and the circuit's player panel.
  test "the events filters' drawer on a computer is the dark glass" do
    visit events_path
    find("[data-filter-fold-toggle]").click
    assert_selector ".filter-fold-panel[data-open]"
    assert_equal "rgba(24, 27, 31, 0.92)", style_of(".filter-fold-panel", "backgroundColor")
    assert_equal "blur(14px)", style_of(".filter-fold-panel", "backdropFilter")
  end

  def finished_tournament # rubocop:disable Metrics/AbcSize
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => 0 })
    entries = Feeds::Standings.ranked(tournament, EventParticipant.standings_for(tournament))
    entries.each_with_index { |entry, i| entry.update_columns(final_position: i + 1) } # rubocop:disable Rails/SkipsModelValidations
    tournament.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    tournament
  end

  def style_of(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
