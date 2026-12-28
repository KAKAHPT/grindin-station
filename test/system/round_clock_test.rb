# frozen_string_literal: true

require "application_system_test_case"

# The round's time left, only the time (owner, 2026-12-13). Phone: beside the player search, level with it, and on
# My table; never in the banner. Computer: centred above My table in the banner; never beside the search.
class RoundClockTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 10.minutes.ago)
    @me = @round.pods.order(:number).first.event_participants.first
    @me.player.user.update!(password: "password123")
  end

  test "on a phone the time sits level with the search and on My table, not in the banner" do
    use_phone_viewport
    sign_in_as(@me.player.user)

    [play_pairings_path(@tournament.slug), play_standings_path(@tournament.slug)].each do |path|
      visit path
      clock = find("[data-round-clock=search]")
      assert_match(/\A\d\d:\d\d\z/, clock.text)
      search = find(path.end_with?("pairings") ? "#pairings-search" : "[data-standings-search] input[name=q]")
      assert_in_delta middle(search), middle(clock), 2, path
      assert_operator right(clock), :<=, page.evaluate_script("document.documentElement.clientWidth"), path
      assert_no_selector "[data-round-clock=banner]", visible: :visible
      assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                   page.evaluate_script("document.documentElement.scrollWidth"), "#{path} scrolls sideways"
    end

    visit play_me_path(@tournament.slug)
    assert_selector "#my_table [data-time-left] .mt-clock", visible: :visible, text: /\A\d\d:\d\d\z/
    assert_no_selector "[data-round-clock=banner]", visible: :visible
  end

  test "on a computer the time is centred above My table and not beside the search; it counts down" do
    sign_in_as(@me.player.user)

    visit play_pairings_path(@tournament.slug)
    clock = find("[data-round-clock=banner]")
    button = find("[data-banner-clock] a", text: "My table")
    assert_in_delta center(button), center(clock), 1.5
    assert_operator bottom(clock), :<=, top(button)
    assert_no_selector "[data-round-clock=search]", visible: :visible

    first = clock.text
    assert_match(/\A\d\d:\d\d\z/, first)
    assert_no_text first, wait: 3

    visit play_me_path(@tournament.slug)
    assert_selector "[data-round-clock=banner]", visible: :visible
    assert_no_selector "#my_table [data-time-left]", visible: :visible
  end

  test "a clock on the page goes from the time left to the table's extra time and to Overtime by itself" do
    @round.update!(started_at: (@tournament.round_minutes.minutes - 3.seconds).ago)
    pod = @round.pods.order(:number).first
    sign_in_as(@me.player.user)
    visit play_me_path(@tournament.slug)
    clock = "[data-round-clock=banner]"
    assert_selector "#{clock} .clk-over", text: /\AOvertime 00:0\d\z/, wait: 8
    # The judge gives time: the table changes by itself, and the clock above it follows.
    pod.update!(extra_time: 1)
    state = Play::TableState.new(participant: @me, round: @round, pod: pod)
    LiveBroadcasts.broadcast_table(state)
    assert_selector "#{clock} .clk-extra", text: /\AExtra time 00:\d\d\z/, wait: 5
    @round.update!(finished_at: nil)
  end

  test "Overtime fits on a narrow phone, on the pairings and on My table" do
    @round.update!(started_at: (@tournament.round_minutes + 25).minutes.ago)
    use_phone_viewport
    sign_in_as(@me.player.user)
    %i[play_pairings_path play_standings_path play_me_path].each do |page_path|
      visit(path = public_send(page_path, @tournament.slug))
      assert_selector ".clk-over", text: /\AOvertime\s+25:\d\d\z/, visible: :visible
      assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                   page.evaluate_script("document.documentElement.scrollWidth"), "#{path} scrolls sideways"
    end
  end

  test "no word of a tournament page's title is broken in two on a narrow phone, in any language" do
    use_phone_viewport(width: 320)
    %i[en pt es].product(%i[play_pairings_path play_standings_path]).each do |locale, page_path|
      visit public_send(page_path, @tournament.slug, locale: locale)
      broken = page.evaluate_script(<<~JS)
        (() => {
          const walk = document.createTreeWalker(document.querySelector("[data-event-header] h1"), NodeFilter.SHOW_TEXT), broken = []
          for (let node; (node = walk.nextNode());) for (const word of node.data.matchAll(/\\S+/g)) {
            const range = document.createRange()
            range.setStart(node, word.index); range.setEnd(node, word.index + word[0].length)
            if (new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size > 1) broken.push(word[0])
          }
          return broken
        })()
      JS
      assert_empty broken, "#{locale} #{page_path}"
    end
  end

  test "Overtime leaves the round's name whole in the organizer's bar on a narrow phone" do
    @round.update!(started_at: 3.hours.ago)
    @tournament.event_organizer.user.update!(password: "password123")
    use_phone_viewport(width: 320)
    sign_in_as(@tournament.event_organizer.user)
    visit organizer_tournament_round_path(@tournament, @round)
    assert_selector ".ob-clock .clk-over", text: /\AOvertime\s+\d\d:\d\d\z/
    name = find(".round-menu-btn .truncate")
    page.execute_script("arguments[0].textContent = 'Quartos de final'", name)
    assert page.evaluate_script("arguments[0].scrollWidth <= arguments[0].clientWidth", name)
  end

  private

  def rect(node) = page.evaluate_script("arguments[0].getBoundingClientRect().toJSON()", node)
  def middle(node) = rect(node).then { |r| r["top"] + (r["height"] / 2.0) }
  def center(node) = rect(node).then { |r| r["left"] + (r["width"] / 2.0) }
  def right(node) = rect(node)["right"]
  def top(node) = rect(node)["top"]
  def bottom(node) = rect(node)["bottom"]
end
