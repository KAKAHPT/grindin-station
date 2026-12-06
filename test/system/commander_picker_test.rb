# frozen_string_literal: true

require "application_system_test_case"

# The Commander field offers real card names while the player types; what is picked is saved and shown.
class CommanderPickerTest < ApplicationSystemTestCase
  test "typing offers the commanders of the list and the pick is saved" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    participant = tournament.event_participants.first
    ["Tymna the Weaver", "Kraum, Ludevic's Opus"].each { |name| CommanderCard.create!(name: name) }
    participant.player.user.update!(password: "password123")
    sign_in_as(participant.player.user)
    visit play_event_path(tournament.slug)

    within("form[data-decklist-form]") do
      find("[data-commander-field='0']").send_keys("tym")
      assert_selector "datalist option[value='Tymna the Weaver']", visible: :all
      find("[data-commander-field='0']").set("Tymna the Weaver")
      find("[data-commander-field='1']").set("kraum, ludevic's opus")
      fill_in "event_participant[decklist]", with: "moxfield.com/decks/abc123"
      find("[type=submit]").click
    end

    assert_selector "[data-commander-field='1'][value=\"Kraum, Ludevic's Opus\"]"
    assert_equal "Tymna the Weaver / Kraum, Ludevic's Opus", participant.reload.commander
    assert_equal "https://moxfield.com/decks/abc123", participant.decklist
  end
end
