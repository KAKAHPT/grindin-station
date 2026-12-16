# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-15 (option B, then "no lines"): the profile in the glass look; since 2026-12-16 (owner's
# design A2 · Janela) the banner is a window set into the glass head card, standing out of its top; nothing separates
# the figures (no lines, no boxes round wins / top 4 / top cuts); events per month and the commanders float under the
# card with no box, no frame round the top commander; the events float too: the filters (years, seasons,
# Tournaments · Leagues) as glass pills, on one line on a phone with the season's name whole, each event a glass card.
class ProfileGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.82)"
  CLEAR = "rgba(0, 0, 0, 0)"
  SIZES = [nil, [1024, 768], [768, 1024], [390, 844], [360, 780]].freeze
  LOOK = <<~JS
    (() => {
      const css = (el, pseudo) => getComputedStyle(el, pseudo);
      const q = (s) => document.querySelector(s);
      const lined = (el) => ["Top", "Right", "Bottom", "Left"].some((side) =>
        parseFloat(css(el)[`border${side}Width`]) > 0 && css(el)[`border${side}Style`] !== "none" &&
        css(el)[`border${side}Color`] !== "rgba(0, 0, 0, 0)");
      const band = q("[data-profile-summary]");
      const floating = q("[data-profile-band]");
      const separators = [band, floating, ...document.querySelectorAll(".pf-stats-row, .pf-stats-row > div, .pf-medals, .pf-ach, .pf-activity, .pf-cmds, .pf-cmd-main, [data-profile-months]")]
        .filter(lined).map((el) => el.className || el.tagName);
      const banner = q(".pf-banner");
      const tools = q("[data-profile-tools]");
      const select = tools.querySelector("select");
      const font = css(select).font;
      const ctx = document.createElement("canvas").getContext("2d");
      ctx.font = font;
      const text = ctx.measureText(select.selectedOptions[0].text).width;
      const room = select.clientWidth - parseFloat(css(select).paddingLeft) - parseFloat(css(select).paddingRight);
      const mid = (el) => { const r = el.getBoundingClientRect(); return Math.round((r.top + r.bottom) / 2); };
      return {
        card: css(q(".pf-card")).backgroundColor, head: css(q(".pf-head")).backgroundImage,
        window: [css(banner).position, css(banner).borderTopLeftRadius,
                 Math.round(q(".pf-card").getBoundingClientRect().top - banner.getBoundingClientRect().top)],
        edge: css(banner, "::after").boxShadow,
        band: css(band).backgroundColor, floating: [css(floating).backgroundColor, css(floating).boxShadow], separators,
        tiles: [...band.querySelectorAll(".pf-ach")].map((t) => [css(t).backgroundImage, css(t).backgroundColor, css(t).boxShadow]),
        cmd: [css(q(".pf-cmd-main")).backgroundColor, css(q(".pf-cmd-main"), "::after").display],
        events: css(q("[data-profile-events-box]")).backgroundColor,
        row: css(q("tr[data-event]:not([hidden]) td:last-child")).backgroundColor,
        inside: q("[data-profile-events-box]").contains(tools),
        seg: css(tools.querySelector(".seg")).backgroundColor, on: css(tools.querySelector(".seg-on")).backgroundColor,
        kinds: css(q("[data-profile-kinds] .seg-on")).backgroundColor,
        arrow: css(select).backgroundImage, fits: room >= text - 0.5,
        line: [tools.querySelector(".seg"), select, q("[data-count]")].map(mid),
        sideways: document.documentElement.scrollWidth > window.innerWidth
      };
    })()
  JS

  setup do
    @user = User.create!(name: "Rita Grind", handle: "rita", email_address: "rita@example.com", password: "password123")
    @user.banner.attach(io: file_fixture("cover2.jpg").open, filename: "cover2.jpg", content_type: "image/jpeg")
    circuit = Circuit.create!(name: "cEDH PT Nationals 2026", event_organizer: event_organizers(:standard_organizer))
    finished_tournament(circuit, "Lisbon Open", Date.new(2026, 10, 10), 1, "Kinnan, Bonder Prodigy")
    finished_tournament(circuit, "Porto Cup", Date.new(2027, 2, 12), 3, "Tymna the Weaver")
    league = LeagueBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :finished,
                                 name: "Liga de Inverno", start_time: Time.zone.local(2026, 11, 20, 14))
    league.event_participants.create!(player: @user.player, accepted_terms: true).update_columns(final_position: 2) # rubocop:disable Rails/SkipsModelValidations
  end

  test "glass head with the banner as a window, nothing between the figures, the band and the events floating" do
    SIZES.each do |size|
      use_phone_viewport(width: size[0], height: size[1]) if size
      visit profile_path("rita")
      page.evaluate_async_script("document.fonts.ready.then(() => arguments[0]())")
      where = size ? "#{size[0]} px" : "computer"
      look = page.evaluate_script(LOOK)

      assert_head(look, where, size && size[0] < 640)
      assert_equal CLEAR, look["events"], "a box round the events (#{where})"
      assert_equal GLASS, look["row"], "an event is a glass card (#{where})"
      assert look["inside"], "the filters sit with the events (#{where})"
      assert_equal GLASS, look["seg"], "year switch glass pill (#{where})"
      assert_equal "rgba(255, 255, 255, 0.12)", look["on"], "picked year (#{where})"
      assert_equal "rgba(255, 255, 255, 0.12)", look["kinds"], "Tournaments · Leagues glass (#{where})"
      assert_not_equal "none", look["arrow"], "the season menu keeps its arrow (#{where})"
      assert look["fits"], "the season's name is cut (#{where})"
      assert_operator look["line"].max - look["line"].min, :<=, 4, "the filters wrap (#{where})"
      assert_not look["sideways"], "the page scrolls sideways (#{where})"
    end
  end

  private

  # The head card: glass, the banner a window standing out of its top (20 px on phones), nothing between the figures;
  # events per month and the commanders float under it.
  def assert_head(look, where, phone)
    assert_equal GLASS, look["card"], "head card (#{where})"
    assert_equal "none", look["head"], "the name block has no grey of its own (#{where})"
    assert_equal ["absolute", "14px", phone ? 20 : 26], look["window"], "the banner is not a window (#{where})"
    assert_includes look["edge"], "inset", "the window's edge (#{where})"
    assert_nothing_between(look, where)
  end

  def assert_nothing_between(look, where)
    assert_equal CLEAR, look["band"], "the figures have no grey of their own (#{where})"
    assert_equal [CLEAR, "none"], look["floating"], "a box round events per month and the commanders (#{where})"
    assert_empty look["separators"], "lines between the figures (#{where})"
    look["tiles"].each { |tile| assert_equal ["none", CLEAR, "none"], tile, "a box round an achievement (#{where})" }
    assert_equal [CLEAR, "none"], look["cmd"], "a frame round the top commander (#{where})"
  end

  def finished_tournament(circuit, name, date, place, commander)
    event = TournamentBuilder.build(players: 3, organizer: event_organizers(:standard_organizer), state: :swiss)
    me = event.event_participants.create!(player: @user.player, accepted_terms: true, commander: commander)
    event.update_columns(name: name, start_time: date.to_time.change(hour: 14), circuit_id: circuit.id, # rubocop:disable Rails/SkipsModelValidations
                         swiss_rounds_count: 1, top_cut_size: 0)
    event.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(event, winners: { 1 => :draw })
    me.update_columns(final_position: place) # rubocop:disable Rails/SkipsModelValidations
    event.update_column(:state, :finished) # rubocop:disable Rails/SkipsModelValidations
  end
end
