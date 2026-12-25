# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/rankings_fixture"

# Search boxes filter as you type (owner, 2026-12-06): no Enter. Each letter narrows the list a moment later, and
# deleting the text brings the whole list back. The box stays the same element, keeps its focus (the phone keeps its
# keyboard) and keeps every letter typed while the page was refreshing.
class LiveSearchTest < ApplicationSystemTestCase
  include RankingsFixture

  test "the event standings narrow while typing and come back when the text is deleted" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    tournament.update_columns(seed: 99, swiss_rounds_count: 2, top_cut_size: 0) # rubocop:disable Rails/SkipsModelValidations
    tournament.rounds.create!(type: SwissRound, number: 1)
    TournamentBuilder.play_round!(tournament, winners: { 1 => 0, 2 => :draw })
    target = tournament.event_participants.min_by(&:created_at)
    use_phone_viewport(width: 390, height: 844)
    visit play_standings_path(tournament.slug)
    assert_selector "tbody tr:not([data-standing-detail])", count: 8

    box = mark_search_box
    box.send_keys(target.name)
    assert_current_path(/q=/)
    assert_selector "tbody tr:not([data-standing-detail])", count: 1, text: target.name
    assert_same_box_focused(target.name)

    box.send_keys(*Array.new(target.name.length, :backspace))
    assert_no_current_path(/q=[^&]/)
    assert_selector "tbody tr:not([data-standing-detail])", count: 8
    assert_same_box_focused("")
  end

  test "the rankings narrow while typing, without Enter" do
    build_rankings_world
    visit rankings_path
    assert_selector "tr[data-player]", count: 4

    mark_search_box.send_keys("carv")
    assert_current_path(/q=carv/)
    assert_selector "tr[data-player]", count: 1, text: "Ana Carvalho"
    assert_same_box_focused("carv")
  end

  test "the organizer roster narrows while typing" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    target = tournament.event_participants.min_by(&:created_at)
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_event_participants_path(tournament, layout: "application")
    assert_equal 8, all("form[action$='/check_in']", visible: :all).size

    box = find_field("query", type: "search")
    box.click
    box.execute_script("this.liveSearchMark = 'kept'")
    box.send_keys(target.name)
    assert_current_path(/query=/)
    assert_selector "form[action$='/check_in']", count: 1, visible: :all
    assert_same_box_focused(target.name)
  end

  private

  # Tags the search box (a JS property: a refresh rewrites attributes) so the test can tell it is still the same
  # element after the page refreshes.
  def mark_search_box
    box = find("form[data-filter-bar] input[type=search]")
    box.click
    box.execute_script("this.liveSearchMark = 'kept'")
    box
  end

  def assert_same_box_focused(value)
    page.document.synchronize(3) do
      state = page.evaluate_script("[document.activeElement.liveSearchMark, document.activeElement.value]")
      raise Capybara::ExpectationNotMet, "focused box: #{state.inspect}" unless state == ["kept", value]
    end
  end
end
