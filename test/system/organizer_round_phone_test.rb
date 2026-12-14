# frozen_string_literal: true

require "application_system_test_case"

# The organizer's round page on a phone (owner on staging, 2026-12-14).
class OrganizerRoundPhoneTest < ApplicationSystemTestCase
  COMMANDER = "Silas Renn, Seeker Adept / Rograkh, Son of Rohgahh"

  setup do
    @tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 5.minutes.ago)
    @pod = @round.pods.order(:number).first
    @pod.event_participants.each { |participant| participant.update!(commander: COMMANDER) }
    use_phone_viewport(width: 390, height: 844)
    sign_in_as(users(:organizer_user))
  end

  # The commander sat further left than the player's name: the name kept an empty slot for a result mark.
  test "a commander starts where the player's name starts, with and without a result" do
    Win.create!(round: @round, event_participant: @pod.event_participants.first)
    visit organizer_tournament_round_path(@tournament, @round)
    rows = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("#pod_#{@pod.id}_state li")].map((row) => {
        // The name's letters themselves, not its box (the box also holds the result mark).
        const walker = document.createTreeWalker(row.querySelector(".sx-name"), NodeFilter.SHOW_TEXT);
        let text = walker.nextNode();
        while (text && !text.textContent.trim()) text = walker.nextNode();
        const range = document.createRange();
        range.selectNodeContents(text);
        const cmd = row.querySelector("[data-commander]");
        return [Math.round(range.getBoundingClientRect().left), Math.round(cmd.getBoundingClientRect().left),
                cmd.scrollWidth > cmd.clientWidth];
      })
    JS
    assert_equal 4, rows.size
    rows.each do |name, commander, cut|
      assert_in_delta name, commander, 1, rows.inspect
      assert cut, "the long commander is cut with an ellipsis: #{rows.inspect}"
    end
  end
  # Where the round bar's parts sit, read in the browser.
  BAR_FACTS = <<~JS
    (() => {
      const box = (selector) => document.querySelector(selector).getBoundingClientRect();
      const bar = box("[data-organizer-round-bar]");
      const menu = box("[data-organizer-round-menu] summary");
      const clock = box("[data-organizer-round-bar] [data-controller~=round-timer]");
      const tools = [...document.querySelectorAll("[data-round-tool]")].map((a) => a.getBoundingClientRect());
      const close = box("[data-round-close] button");
      return { sameRow: Math.abs(menu.top - clock.top) < 2, toolsRow: new Set(tools.map((t) => Math.round(t.top))).size,
               widths: tools.map((t) => Math.round(t.width)), toolsSpan: Math.round(tools[2].right - tools[0].left),
               bar: Math.round(bar.width), close: Math.round(close.width), fits: document.documentElement.scrollWidth };
    })()
  JS

  # The colours of a table's rows once a winner is picked (arguments[0]: the table's selector).
  PICK_LOOK = <<~JS
    (() => {
      const rows = [...document.querySelectorAll(`${arguments[0]} li[data-pod-result-target=row]`)];
      const style = (el) => getComputedStyle(el);
      const picked = rows.find((row) => row.dataset.selected === "true");
      return { picked: style(picked).backgroundColor, bar: style(picked).boxShadow,
               trophy: style(picked.querySelector(".ox-pick")).backgroundColor,
               others: rows.filter((row) => row !== picked).map((row) => style(row).opacity) };
    })()
  JS

  # Owner's option A (2026-12-14): the rounds are one button like the public pairings' ("Round 1 ⌄"), the clock beside
  # it, then Standings, Pairings and Slips side by side at one width, then Close round across.
  test "the round bar: a round button with the clock beside it, three equal tools, then Close round" do
    @tournament.update_columns(swiss_rounds_count: 4) # rubocop:disable Rails/SkipsModelValidations
    visit organizer_tournament_round_path(@tournament, @round)

    bar = find("[data-organizer-round-bar]")
    assert_no_selector "[data-organizer-round-bar] ul"
    assert_includes bar.find("[data-organizer-round-menu] summary").text, "Round 1"
    facts = page.evaluate_script(BAR_FACTS)
    assert facts["sameRow"], facts.inspect
    assert_equal 1, facts["toolsRow"], facts.inspect
    assert_operator facts["widths"].max - facts["widths"].min, :<=, 1, facts.inspect
    assert_in_delta facts["bar"], facts["toolsSpan"], 1, facts.inspect
    assert_in_delta facts["bar"], facts["close"], 1, facts.inspect
    assert_equal 390, facts["fits"]

    bar.find("[data-organizer-round-menu] summary").click
    within("[data-organizer-round-menu] .round-menu-panel") do
      assert_selector "a[aria-current=page]", text: "Round 1"
      %w[2 3 4].each { |number| assert_selector "[aria-disabled=true]", text: "Round #{number}" }
    end
  end

  # Owner's option A (2026-12-14): the picked winner's row turns gold with a bar at its left and a full trophy, the
  # others fade, and Confirm names who wins. Before, a tap showed nothing.
  test "picking a table's winner shows it in gold and names it on Confirm" do
    visit organizer_tournament_round_path(@tournament, @round)
    rows = all("#pod_#{@pod.id} li[data-pod-result-target=row]")
    picked = rows[1]
    name = picked["data-name"]
    picked.find(".sx-name").click

    assert_selector "#pod_#{@pod.id} [data-pod-result-target=confirm] button", text: "Confirm: #{name} wins"
    look = nil
    # The row's colour fades in (transition-colors): read it once it has.
    page.document.synchronize do
      look = page.evaluate_script(PICK_LOOK, "#pod_#{@pod.id}")
      look["picked"].include?("0.14") || raise(Capybara::ElementNotFound)
    end
    assert_match(/233, 213, 140/, look["picked"], look.inspect)
    assert_match(/233, 213, 140/, look["bar"], look.inspect)
    assert_match(/233, 213, 140/, look["trophy"], look.inspect)
    assert_equal ["0.45"] * 3, look["others"], look.inspect

    picked.find(".sx-name").click
    assert_no_selector "#pod_#{@pod.id} li[data-selected]"
    find("#pod_#{@pod.id} button", text: "Draw").click
    assert_selector "#pod_#{@pod.id} [data-pod-result-target=confirm] button", text: "Confirm: draw"
  end
end
