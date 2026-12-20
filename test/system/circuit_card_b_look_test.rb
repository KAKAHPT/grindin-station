# frozen_string_literal: true

require "application_system_test_case"

# The circuit card, the owner's option B (2026-12-17), read in the browser on /circuits, /events and the organizer's
# page, on a computer and on phones: the site's glass, the banner framed inside the card with the Road mark on its
# top-right corner, the name under the banner, the three figures in one row, then the foot (2026-12-20, owner): the
# leader in white with no box and no points, the state word at its right on the same line, not bold; nothing past the
# card.
class CircuitCardBLookTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.82)"
  WHITE = "rgb(255, 255, 255)"

  setup do
    @organizer = event_organizers(:standard_organizer)
    @circuit = circuits(:standard_circuit)
    @circuit.update!(event_organizer: @organizer, featured: true, name: "Circuito Nacional de Teste 2026")
    Tournament.create!(name: "Stage 1", event_organizer: @organizer, circuit: @circuit, state: :registration_open,
                       start_time: 6.days.from_now, end_time: 6.days.from_now + 8.hours, road_ticket_count: 6,
                       address: "Rua Nova 4, Braga")
    @circuit.circuit_standings.create!(player: players(:player_one), points: 320, best_result: 200, events_count: 1,
                                       events_counted: 1, tiebreak: [1])
  end

  test "on a computer every list shows the same card" do
    page.driver.browser.manage.window.resize_to(1280, 900)
    [circuits_path, events_path, organizer_profile_path(@organizer.user.handle)].each do |path|
      visit path
      look = card_look
      assert_equal GLASS, look["background"], "#{path}: the card is not the glass"
      assert_framed(look, path)
      assert_equal 1, look["figureRows"], "#{path}: the figures are not on one row"
      assert_operator look["nameTop"], :>=, look["cover"]["bottom"], "#{path}: the name is over the banner"
      assert_foot(look, path)
      assert_operator look["scrollWidth"], :<=, look["clientWidth"], "#{path}: something runs past the card"
    end
  end

  test "on phones the card fits, the mark stays clear of the Featured tag" do
    [390, 360].each do |width|
      use_phone_viewport(width: width, height: 800)
      visit circuits_path(locale: "pt")
      look = card_look
      assert_framed(look, width)
      assert_foot(look, width)
      assert_operator look["scrollWidth"], :<=, look["clientWidth"], "#{width}: something runs past the card"
      assert_operator look["pageWidth"], :<=, width, "#{width}: the page scrolls sideways"
      feat = look["feat"]
      mark = look["mark"]
      apart = feat["right"] <= mark["left"] || feat["bottom"] <= mark["top"] || feat["top"] >= mark["bottom"]
      assert apart, "#{width}: the Featured tag covers the Road mark"
    end
  end

  private

  def assert_framed(look, where)
    cover = look["cover"]
    card = look["card"]
    assert_operator cover["left"] - card["left"], :>=, 6, "#{where}: the banner is not inside the card"
    assert_operator cover["top"] - card["top"], :>=, 6, "#{where}: the banner touches the card's top"
    assert_operator look["coverRadius"], :>=, 8, "#{where}: the banner has square corners"
    assert_mark_on_cover(look["mark"], cover, where)
  end

  def assert_foot(look, where) # rubocop:disable Metrics/AbcSize
    assert_equal WHITE, look["leaderColour"], "#{where}: the leader is not white"
    assert_equal "rgba(0, 0, 0, 0)", look["leadBackground"], "#{where}: the leader sits in a box"
    assert_nil look["points"], "#{where}: the leader's points show"
    state = look["state"]
    lead = look["lead"]
    assert state, "#{where}: no state word in the foot"
    assert_operator state["left"], :>, lead["right"], "#{where}: the state is not at the leader's right"
    assert_operator (state["top"] + state["bottom"] - lead["top"] - lead["bottom"]).abs, :<=, 4,
                    "#{where}: the state is not on the leader's line"
    assert_operator look["stateWeight"], :<, 700, "#{where}: the state is bold"
  end

  def assert_mark_on_cover(mark, cover, where)
    assert mark, "#{where}: no Road mark"
    assert_operator mark["right"], :<=, cover["right"], "#{where}: the mark leaves the banner"
    assert_operator mark["top"], :>=, cover["top"], "#{where}: the mark leaves the banner"
    middle = cover["left"] + ((cover["right"] - cover["left"]) / 2)
    assert_operator mark["left"], :>, middle, "#{where}: the mark is not at the right"
  end

  def card_look # rubocop:disable Metrics/MethodLength
    assert_selector "a.circuit-card[data-circuit='#{@circuit.id}'] [data-circuit-leader]"
    page.evaluate_script(<<~JS)
      (() => {
        const card = document.querySelector("a.circuit-card[data-circuit='#{@circuit.id}']");
        const box = (el) => { if (!el) return null; const r = el.getBoundingClientRect();
                              return { left: r.left, right: r.right, top: r.top, bottom: r.bottom }; };
        const cover = card.querySelector(".cc-cov");
        const tops = new Set([...card.querySelectorAll(".cc-figs > div")].map((d) => Math.round(d.getBoundingClientRect().top)));
        return {
          background: getComputedStyle(card).backgroundColor,
          card: box(card), cover: box(cover), mark: box(card.querySelector("[data-road-mark]")),
          feat: box(card.querySelector("[data-circuit-featured]")),
          coverRadius: parseFloat(getComputedStyle(cover).borderTopLeftRadius),
          nameTop: card.querySelector(".cc-name").getBoundingClientRect().top,
          figureRows: tops.size,
          leaderColour: getComputedStyle(card.querySelector("[data-circuit-leader] i")).color,
          leadBackground: getComputedStyle(card.querySelector("[data-circuit-leader]")).backgroundColor,
          lead: box(card.querySelector("[data-circuit-leader] i")),
          points: box(card.querySelector("[data-circuit-leader] em")),
          state: box(card.querySelector(".cc-foot [data-circuit-state]")),
          stateWeight: parseInt(getComputedStyle(card.querySelector("[data-circuit-state]")).fontWeight, 10),
          scrollWidth: card.scrollWidth, clientWidth: card.clientWidth,
          pageWidth: document.documentElement.scrollWidth
        };
      })()
    JS
  end
end
