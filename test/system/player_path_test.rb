# frozen_string_literal: true

require "application_system_test_case"

# Final standings in a real browser: a name opens the player's path in a dialog, an opponent's name
# swaps it for theirs, and the dialog closes.
class PlayerPathTest < ApplicationSystemTestCase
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

  test "the × is a small light round button and opening the dialog does not ring it" do
    visit play_standings_path(@tournament.slug)
    click_link @winner.name

    within "dialog[data-player-path-dialog][open]" do
      close = find("button[data-path-close]")
      assert_operator close.evaluate_script("this.getBoundingClientRect().width"), :<=, 28
      assert_includes close[:class], "bg-white/15"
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
end
