# frozen_string_literal: true

require "application_system_test_case"

# Drop on the /my-events "Playing now" card asks first: nothing happens unless the player confirms. The same window as
# on the event page, and for leaving a league (owner, 2026-12-24; the browser's own window before).
class MyEventsDropTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    @user = users(:player_one)
    @seat = @tournament.event_participants.first
    @seat.update!(player: @user.player)
  end

  test "Drop asks in the site's window: Keep my place keeps the player in, Drop drops them" do
    sign_in_as(@user)
    visit my_events_path
    ticket = "[data-my-live='#{@tournament.slug}']"

    find("#{ticket} [data-my-drop]").click
    within "[data-drop-dialog][open]" do
      assert_text "Drop from the event"
      assert_text I18n.t("my_events.drop_confirm")
      click_button "Keep my place"
    end
    assert_no_selector "[data-drop-dialog][open]"
    assert_selector "#{ticket} [data-my-drop]"
    assert_not @seat.reload.dropped?

    find("#{ticket} [data-my-drop]").click
    find("[data-drop-dialog][open] [data-drop-confirm]").click
    assert_selector "[data-bell-notice]", text: I18n.t("flash.bell.registration_canceled", event: @tournament.name)
    assert_no_selector "[data-flash]"
    assert_current_path my_events_path
    assert_selector "#{ticket} [data-my-dropped]"
    assert_predicate @seat.reload, :dropped?
  end

  test "Leave the league asks in the same window, on My events and on the league's page" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    entry = league.event_participants.first
    entry.update!(player: @user.player)
    sign_in_as(@user)

    pages = { my_events_path => "[data-my-live='#{league.slug}'] [data-my-leave]",
              league_path(league) => "[data-league-leave]" }
    looks =
      pages.map do |path, button|
        visit path
        find(button).click
        within("[data-drop-dialog][open]") do
          assert_selector "h2", text: "Leave the league"
          assert_text I18n.t("leagues.registration.confirm_leave")
        end
        dialog_look.tap { click_button "Back" }
      end
    assert_equal looks.first, looks.last, "one window, pixel for pixel"
    assert_not entry.reload.dropped?

    find("[data-league-leave]").click
    find("[data-drop-dialog][open] [data-drop-confirm]").click
    assert_selector "[data-registration=dropped]"
    assert_predicate entry.reload, :dropped?
  end

  private

  def dialog_look
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-drop-dialog][open] :is(h2, [data-drop-text], button)")].map((el) => {
        const s = getComputedStyle(el), r = el.getBoundingClientRect(), box = el.closest("dialog").getBoundingClientRect();
        return [s.fontSize, s.fontWeight, s.color, s.backgroundColor, r.top - box.top, r.left - box.left, r.width, r.height];
      })
    JS
  end
end
