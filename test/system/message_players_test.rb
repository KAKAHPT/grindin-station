# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-06: the organizer sends one message to all the players (a ready-made one, changed or not, or their
# own words) and each player gets it on the bell.
class MessagePlayersTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "a ready-made message fills the box, can be changed and reaches every player" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    find("[data-message-open]").click
    within("[data-message-dialog]") do
      find("[data-message-preset=lunch]").click
      box = find("textarea")
      assert_equal I18n.t("organizer.messages.presets.lunch.text"), box.value
      box.fill_in with: "Lunch break from 12:30 to 13:30."
      find("[data-message-send]").click
    end
    assert_text I18n.t("flash.notice.event_message_sent", count: 4)
    assert_equal(["Lunch break from 12:30 to 13:30."] * 4,
                 Notification.where(kind: "event_message").map { |notification| notification.subject.body })
  end

  test "the organizer writes their own words, in a dialog in Organizer mode's glass" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    find("[data-message-open]").click
    within("[data-message-dialog]") do
      box = find("textarea")
      assert_equal I18n.t("organizer.messages.write_placeholder"), box[:placeholder]
      assert_equal "rgba(28, 31, 35, 0.97)",
                   evaluate_script("getComputedStyle(document.querySelector('[data-message-dialog]')).backgroundColor")
      box.fill_in with: "Parking closes at 20:00, move your cars."
      find("[data-message-send]").click
    end
    assert_text I18n.t("flash.notice.event_message_sent", count: 4)
    assert_equal ["Parking closes at 20:00, move your cars."], EventMessage.pluck(:body)
  end

  test "typing a name lists the roster's players and the message goes only to the chosen ones" do
    late = @tournament.event_participants.first(2)
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    find("[data-message-open]").click
    within("[data-message-dialog]") do
      assert_no_selector "[data-message-option]", visible: :visible
      late.each do |participant|
        find("[data-message-search]").fill_in with: participant.player.name.first(6)
        find("[data-message-option][data-id='#{participant.id}']").click
      end
      assert_selector "[data-message-chosen]", count: 2
      assert_equal I18n.t("organizer.messages.send_some.other", count: 2), find("[data-message-send]").value
      first("[data-message-chosen] button").click
      assert_equal I18n.t("organizer.messages.send_some.one"), find("[data-message-send]").value
      find("textarea").fill_in with: "You are late: table 2 is waiting."
      find("[data-message-send]").click
    end
    assert_text I18n.t("flash.notice.event_message_sent", count: 1)
    assert_equal [late.last.player.user_id], Notification.where(kind: "event_message").pluck(:user_id)
  end

  # Owner, 2026-12-06 (staging): sending seemed to freeze the page, which waited with no sign and then loaded again.
  test "sending answers in place: the dialog closes, the notice shows and the page is not loaded again" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    execute_script("window.samePage = true")
    find("[data-message-open]").click
    within("[data-message-dialog]") do
      assert_equal I18n.t("organizer.messages.sending"), find("[data-message-send]")["data-turbo-submits-with"]
      find("textarea").fill_in with: "Round 2 starts in five minutes."
      find("[data-message-send]").click
    end
    assert_text I18n.t("flash.notice.event_message_sent", count: 4)
    assert_no_selector "[data-message-dialog][open]"
    assert evaluate_script("window.samePage === true"), "the page was loaded again"
    find("[data-message-open]").click
    assert_equal "", find("[data-message-dialog] textarea").value
  end

  # Owner, 2026-12-06 (iPhone on staging): after a send the page stayed frozen until a reload. A modal <dialog> taken
  # off the page while open (Turbo swapping the body) can leave an iPhone's page inert, so it closes first.
  test "a dialog still open closes before Turbo swaps the page" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    find("[data-message-open]").click
    assert_selector "[data-message-dialog][open]"
    execute_script(<<~JS)
      const dialog = document.querySelector("[data-message-dialog]")
      document.addEventListener("turbo:before-render", () => { window.openAtSwap = dialog.open }, { once: true })
      document.addEventListener("turbo:load", () => { document.documentElement.dataset.swapped = "1" }, { once: true })
      Turbo.visit(location.href)
    JS
    assert_selector "html[data-swapped]"
    assert evaluate_script("window.openAtSwap === false"), "the open dialog was swapped out without being closed"
    assert_no_selector "dialog[open]"
  end
end
