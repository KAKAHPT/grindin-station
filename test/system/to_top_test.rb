# frozen_string_literal: true

require "application_system_test_case"

# Back to the top on the pairings and the standings (owner, 2026-12-13): hidden at the top of the page, shown once the
# page is scrolled down more than a screen, a tap takes the page back to its top. Other event pages have none.
class ToTopTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 40, organizer: event_organizers(:standard_organizer))
    @tournament.update_columns(swiss_rounds_count: 3) # rubocop:disable Rails/SkipsModelValidations
    @tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(@tournament, winners: (1..10).index_with(0))
  end

  test "on a phone the pairings show it once scrolled down and it goes back to the top" do
    use_phone_viewport(width: 390, height: 700)
    visit play_pairings_path(@tournament.slug)

    assert_hidden_button
    page.execute_script("window.scrollTo(0, window.innerHeight * 2)")
    assert_selector "button[data-to-top][data-shown]"
    sleep 0.3 # the fade in ends
    assert_equal "1", style("opacity")

    find("button[data-to-top]").click
    assert_scrolled_to_top
    assert_hidden_button
  end

  test "the standings have it too, and a live refresh keeps it shown" do
    use_phone_viewport(width: 390, height: 700)
    visit play_standings_path(@tournament.slug)

    assert_hidden_button
    page.execute_script("window.scrollTo(0, window.innerHeight * 2)")
    assert_selector "button[data-to-top][data-shown]"

    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6
    assert_selector "button[data-to-top][data-shown]"
  end

  test "the event page has none" do
    visit play_event_path(@tournament.slug)

    assert_selector "h1"
    assert_no_selector "button[data-to-top]", visible: :all
  end

  private

  def assert_hidden_button
    assert_selector "button[data-to-top]:not([data-shown])", visible: :all
    sleep 0.3
    assert_equal "0", style("opacity")
  end

  def assert_scrolled_to_top
    Timeout.timeout(3) { sleep 0.05 until page.evaluate_script("window.scrollY").zero? }
  end

  def style(property)
    page.evaluate_script("getComputedStyle(document.querySelector('button[data-to-top]')).#{property}")
  end
end
