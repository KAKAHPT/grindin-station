# frozen_string_literal: true

require "application_system_test_case"

# Registration opens at a set time (2026-12-17): the event page waits with the opening time, then reloads
# itself at that moment and the Register form is there, without the player touching anything.
class RegistrationOpensAtSystemTest < ApplicationSystemTestCase
  test "the page shows the opening time, then the form by itself once the time comes" do
    tournament = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    tournament.update!(start_time: 2.days.from_now, end_time: 3.days.from_now)
    sign_in_as users(:player_one)
    tournament.update!(registration_opens_at: 4.seconds.from_now)

    visit play_event_path(tournament.slug)
    assert_selector "[data-registration-opens]", text: /\ARegistration opens on /
    assert_no_selector "[data-registration] form button", text: I18n.t("play.events.enrol")

    using_wait_time(15) do
      assert_selector "[data-registration] form button", text: I18n.t("play.events.enrol")
    end
    assert_no_selector "[data-registration-opens]"
  end
end
