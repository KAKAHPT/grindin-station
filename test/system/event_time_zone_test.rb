# frozen_string_literal: true

require "application_system_test_case"

# The Time zone field of the event form (owner, 2026-12-22): on a new event it follows the country until a zone is
# picked by hand; on a saved one the country moves nothing.
class EventTimeZoneFieldTest < ApplicationSystemTestCase
  setup do
    sign_in_as(users(:organizer_user))
    use_phone_viewport
  end

  test "a new event's zone follows the country until one is picked by hand" do
    visit new_organizer_tournament_path
    select "Brazil", from: "tournament[country]"
    assert_field "tournament[time_zone]", with: "America/Sao_Paulo"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390

    find("select[name='tournament[time_zone]'] option[value='America/Manaus']").select_option
    select "Spain", from: "tournament[country]"
    assert_field "tournament[time_zone]", with: "America/Manaus"
  end

  test "a saved event's zone stays when the country changes" do
    event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit edit_organizer_tournament_path(event)
    select "Brazil", from: "tournament[country]"
    assert_field "tournament[time_zone]", with: "Europe/Lisbon"
  end
end
