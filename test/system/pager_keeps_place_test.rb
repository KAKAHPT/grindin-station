# frozen_string_literal: true

require "application_system_test_case"

# Next / Previous under a long list opens the other page at the same place, not at the top.
class PagerKeepsPlaceTest < ApplicationSystemTestCase
  test "Next under the standings keeps the scroll" do
    tournament = TournamentBuilder.build(players: 60, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    visit play_standings_path(tournament.slug)
    following = find("a[rel=next]")
    page.execute_script("arguments[0].scrollIntoView({ block: 'center' })", following)
    before = page.evaluate_script("window.scrollY")
    assert_operator before, :>, 200

    following.click

    assert_text "Page 2 of 3"
    assert_in_delta before, page.evaluate_script("window.scrollY"), 60
  end
end
