# frozen_string_literal: true

require "application_system_test_case"

# Road to Euro on the tournament form (2026-12-16): ticking "This tournament gives tickets" shows the Tickets
# field; unticking empties it, so the tournament saves as not a qualifier; a 1v1 format hides the section.
class RoadFieldsTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    sign_in_as(users(:organizer_user))
  end

  test "tick to give tickets, untick to stop, and the tournament saves either way" do
    visit edit_organizer_tournament_path(@tournament)
    count = "tournament[road_ticket_count]"
    assert_no_field count

    check "road_gives"
    fill_in count, with: "3"
    find("[data-settings] form [type=submit]").click
    assert_text I18n.t("flash.notice.tournament_updated")
    assert_equal 3, @tournament.reload.road_ticket_count

    visit edit_organizer_tournament_path(@tournament)
    assert_field count, with: "3"
    uncheck "road_gives"
    assert_no_field count
    find("[data-settings] form [type=submit]").click
    assert_text I18n.t("flash.notice.tournament_updated")
    assert_nil @tournament.reload.road_ticket_count
  end

  test "another format hides the section and gives no tickets; back to cEDH they are as they were" do
    @tournament.update!(road_ticket_count: 4)
    visit edit_organizer_tournament_path(@tournament)
    select "Bracket 3", from: "tournament[game_format]"
    assert_no_selector "[data-road-fields]"
    select "cEDH", from: "tournament[game_format]"
    assert_field "tournament[road_ticket_count]", with: "4"
    assert_checked_field "road_gives"

    select "Casual", from: "tournament[game_format]"
    find("[data-settings] form [type=submit]").click
    assert_text I18n.t("flash.notice.tournament_updated")
    assert_equal [nil, "casual"], [@tournament.reload.road_ticket_count, @tournament.game_format]
  end

  test "a refused save in another format does not lose the tickets of who goes back to cEDH" do
    @tournament.update!(road_ticket_count: 4)
    visit edit_organizer_tournament_path(@tournament)
    select "Casual", from: "tournament[game_format]"
    page.execute_script(<<~JS) # an end before the start
      const ends = document.getElementsByName("tournament[end_time]")[0];
      ends.value = ends.value.replace(/^\\d+/, "2020");
    JS
    find("[data-settings] form [type=submit]").click
    assert_selector "[data-road-fields-kept-value='4']", visible: :all

    select "cEDH", from: "tournament[game_format]"
    assert_checked_field "road_gives"
    assert_field "tournament[road_ticket_count]", with: "4"
  end

  test "a new tournament in a 1v1 format hides the section" do
    visit new_organizer_tournament_path
    assert_selector "[data-road-fields]"
    find("[data-format-kinds] label", text: "1v1").click
    select "Pauper", from: "tournament[game_format]"
    assert_no_selector "[data-road-fields]"
  end
end
