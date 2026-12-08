# frozen_string_literal: true

require "application_system_test_case"

# Drop on the /my-events "Playing now" card asks first: nothing happens unless the player confirms.
class MyEventsDropTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    @user = users(:player_one)
    @seat = @tournament.event_participants.first
    @seat.update!(player: @user.player)
  end

  test "Drop asks for confirmation: cancelling keeps the player in, accepting drops them" do
    sign_in_as(@user)
    visit my_events_path
    ticket = "[data-my-live='#{@tournament.slug}']"

    message = dismiss_confirm { within(ticket) { click_button I18n.t("my_events.drop") } }
    assert_equal I18n.t("my_events.drop_confirm"), message
    assert_selector "#{ticket} [data-my-drop]"
    assert_not @seat.reload.dropped?

    accept_confirm { within(ticket) { click_button I18n.t("my_events.drop") } }
    assert_selector "[data-bell-notice]", text: I18n.t("flash.bell.registration_canceled", event: @tournament.name)
    assert_no_selector "[data-flash]"
    assert_current_path my_events_path
    assert_selector "#{ticket} [data-my-dropped]"
    assert_predicate @seat.reload, :dropped?
  end
end
