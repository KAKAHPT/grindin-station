# frozen_string_literal: true

require "application_system_test_case"

# Final standings in a real browser: a name opens the player's path in a dialog, an opponent's name
# swaps it for theirs, and the dialog closes.
class PlayerPathTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include SeenColour

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 1, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 1.hour.ago)
    TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
    @winner, @loser = round.pods.find_by!(number: 1).seatings.order(:order).first(2).map(&:event_participant)
    @tournament.update!(state: :finished)
  end

  test "a name opens the path, an opponent's name shows theirs, and the dialog closes" do
    visit play_standings_path(@tournament.slug)
    assert_no_selector "dialog[data-player-path-dialog][open]"

    click_link @winner.name
    within "dialog[data-player-path-dialog][open]" do
      assert_selector "h3", text: @winner.name
      assert_selector "[data-path-result=win]"
      click_link @loser.name
      assert_selector "h3", text: @loser.name
      assert_selector "[data-path-result=loss]"
      find("button[data-action='player-path#close']").click
    end
    assert_no_selector "dialog[data-player-path-dialog][open]"
    assert_no_selector "turbo-frame#player_path h3", visible: :all
  end

  test "on a small phone the four numbers each stay on one line" do
    use_phone_viewport(width: 360, height: 780)
    visit play_standings_path(@tournament.slug)
    click_link @winner.name

    within "dialog[data-player-path-dialog][open] [data-path-stats]" do
      assert_selector "b", count: 4
      lines = page.evaluate_script(<<~JS)
        [...document.querySelectorAll("[data-path-stats] b")].map((b) =>
          Math.round(b.getBoundingClientRect().height / parseFloat(getComputedStyle(b).lineHeight)))
      JS
      assert_equal [1, 1, 1, 1], lines
    end
  end

  # Owner, 2026-12-09: the small grey × could hardly be seen; now a white Close button with dark text and a ×, like the
  # staff's decklist window.
  test "Close is a white button with dark text and opening the dialog does not ring it" do
    visit play_standings_path(@tournament.slug)
    click_link @winner.name

    within "dialog[data-player-path-dialog][open]" do
      close = find("button[data-path-close]", text: I18n.t("common.close"))
      assert_selector "button[data-path-close] svg"
      colours = close.evaluate_script("[getComputedStyle(this).backgroundColor, getComputedStyle(this).color]")
      assert_equal ["rgb(240, 242, 245)", "rgb(17, 19, 22)"], colours
    end
    # The dialog takes the focus itself, so the × shows no focus ring.
    assert_equal "DIALOG", page.evaluate_script("document.activeElement.tagName")
  end

  test "View profile in the dialog opens the player's profile page" do
    @winner.player.user.update!(handle: "path-winner", visibility: "public")
    visit play_standings_path(@tournament.slug)

    click_link @winner.name
    within("dialog[data-player-path-dialog][open]") { click_link "View profile" }

    assert_current_path profile_path("path-winner")
    assert_no_text "Content missing"
  end

  # Owner, 2026-12-05: the page behind scrolled with the dialog, and after leaving and coming back the path sat
  # under the standings (a restored snapshot kept the dialog open, no longer on top).
  test "while the path is open the page behind does not scroll, and it scrolls again once closed" do
    visit play_standings_path(@tournament.slug)
    click_link @winner.name
    assert_selector "dialog[data-player-path-dialog][open] h3", text: @winner.name

    assert_equal "hidden", page.evaluate_script("getComputedStyle(document.documentElement).overflowY")
    dialog_style = "getComputedStyle(document.querySelector('[data-player-path-dialog]'))"
    assert_equal "contain", page.evaluate_script("#{dialog_style}.overscrollBehaviorY")

    find("button[data-path-close]").click
    assert_no_selector "dialog[data-player-path-dialog][open]"
    assert_no_selector "html.path-open", visible: :all
    assert_equal "visible", page.evaluate_script("getComputedStyle(document.documentElement).overflowY")
  end

  test "leaving with the path open and coming back shows the standings without it" do
    visit play_standings_path(@tournament.slug)
    click_link @winner.name
    assert_selector "dialog[data-player-path-dialog][open] h3", text: @winner.name

    page.execute_script("Turbo.visit(#{play_pairings_path(@tournament.slug).to_json})")
    assert_current_path play_pairings_path(@tournament.slug)
    go_back
    assert_current_path play_standings_path(@tournament.slug)
    assert_selector "[data-standings-card]"

    assert_no_selector "dialog[data-player-path-dialog][open]", visible: :all
    assert_no_selector "turbo-frame#player_path h3", visible: :all
    assert_equal "visible", page.evaluate_script("getComputedStyle(document.documentElement).overflowY")
    # And it opens again, on top.
    click_link @loser.name
    assert_selector "dialog[data-player-path-dialog][open] h3", text: @loser.name
    assert page.evaluate_script("document.querySelector('[data-player-path-dialog]').matches(':modal')")
  end

  test "the path is a step lighter than the page's dark surface" do
    visit play_standings_path(@tournament.slug)
    click_link @winner.name
    assert_selector "dialog[data-player-path-dialog][open] h3", text: @winner.name

    assert_operator seen("dialog[data-player-path-dialog]"), :>=, 140, "the dialog is lighter"
    assert_operator seen("dialog[data-player-path-dialog] .path-step"), :>=, 200, "the round cards too"
  end

  test "on a phone the page behind stays put while the path is open, and the × is easy to hit" do
    use_phone_viewport
    visit play_standings_path(@tournament.slug)
    page.execute_script("document.querySelector('[data-site-footer]').style.marginTop = '1500px'; scrollTo(0, 300)")
    click_link @winner.name
    assert_selector "dialog[data-player-path-dialog][open] h3", text: @winner.name

    # The body is pinned where the reader was (iPhones scroll the page behind otherwise).
    pinned = page.evaluate_script("[getComputedStyle(document.body).position, document.body.style.top]")
    assert_equal ["fixed", "-300px"], pinned
    # A finger a little outside Close still hits it.
    hit = page.evaluate_script(<<~JS)
      (() => {
        const r = document.querySelector("[data-path-close]").getBoundingClientRect();
        const el = document.elementFromPoint(r.left - 6, r.bottom + 6);
        return !!el?.closest("[data-path-close]");
      })()
    JS
    assert hit, "Close takes a tap just outside it"

    find("button[data-path-close]").click
    assert_no_selector "dialog[data-player-path-dialog][open]"
    assert_no_selector "html.path-open", visible: :all
    assert_equal ["static", 300],
                 page.evaluate_script("[getComputedStyle(document.body).position, Math.round(scrollY)]")
  end
end
