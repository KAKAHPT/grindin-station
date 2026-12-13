# frozen_string_literal: true

require "application_system_test_case"

# Organizer forms (staff, searches…): light, almost white fields with dark grey text, so what the organizer types
# reads at a glance (owner, 2026-12-05). The event forms (tournament and league New, Settings, Edit) moved to About's
# look on 2026-12-13 (owner): dark glass fields with white letters.
class OrganizerFieldsTest < ApplicationSystemTestCase
  FIELD_COLOURS = <<~JS
    ((id) => {
      const style = getComputedStyle(document.getElementById(id));
      const channels = (colour) => colour.match(/\\d+/g).slice(0, 3).map(Number);
      return [Math.min(...channels(style.backgroundColor)), Math.max(...channels(style.color))];
    })
  JS

  setup { sign_in_as(users(:organizer_user)) }

  test "the tournament and league forms have dark glass fields with white letters" do
    visit new_organizer_tournament_path
    fill_in "Name", with: "Torneio de teste"
    assert_glass_field "tournament_name"

    visit new_organizer_league_path
    assert_glass_field "league_name"
  end

  # Owner, 2026-12-11 (phone, the roster): the search box was grey with grey letters.
  test "the roster's and the round page's search boxes are light with dark text, on a phone too" do
    tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: Time.current)

    [false, true].each do |phone|
      use_phone_viewport if phone
      visit organizer_tournament_event_participants_path(tournament, layout: "application")
      assert_selector "input#query"
      assert_light_field "query"
      visit organizer_tournament_round_path(tournament, round)
      assert_selector "input#table-search"
      assert_light_field "table-search"
    end
  end

  private

  # Glass: white at a few per cent over the dark card, white letters.
  def assert_glass_field(id)
    style = page.evaluate_script("(() => { const s = getComputedStyle(document.getElementById(#{id.to_json})); " \
                                 "return [s.backgroundColor, s.color]; })()")
    assert_match(/\Argba\(255, 255, 255, 0\.0\d+\)\z/, style[0], "the field is not dark glass")
    assert_equal "rgb(255, 255, 255)", style[1], "the typed text is not white"
  end

  def assert_light_field(id)
    lightest_channel, darkest_text = page.evaluate_script("#{FIELD_COLOURS}(#{id.to_json})")
    assert_operator lightest_channel, :>=, 225, "the field's background is not almost white"
    assert_operator darkest_text, :<=, 70, "the typed text is not dark grey"
  end
end
