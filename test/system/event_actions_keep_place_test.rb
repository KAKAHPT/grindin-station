# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-13: "see what actions there are during the events that have this behaviour". An action that comes
# back to the same page (My table's I won and Call a judge, the event page's Check in, the league's decklist Save and
# Leave) loaded the page again and showed it from the top; the league page also went back to its top for everyone
# whenever someone opened or joined a table (a live refresh). They are refreshed in place now and keep the place.
# The league's tests are in league_actions_keep_place_test.rb.
class EventActionsKeepPlaceTest < ApplicationSystemTestCase
  include KeepPlace

  test "My table: Call a judge keeps the place" do
    tournament, player = running_tournament
    use_phone_viewport(width: 390, height: 520)
    sign_in_as(player)
    visit play_me_path(tournament.slug)

    scroll_to_and_mark("[data-call-judge]")
    find("[data-call-judge]").click

    assert_selector "[data-judge-called]"
    assert_kept_place
  end

  test "My table: I won keeps the place" do
    tournament, player = running_tournament
    tournament.update!(result_confirmation: "one")
    use_phone_viewport(width: 390, height: 520)
    sign_in_as(player)
    visit play_me_path(tournament.slug)

    scroll_to_and_mark("[data-report-buttons] form:first-child button")
    find("[data-keep-mark]").click

    assert_no_selector "[data-report-buttons]"
    assert_kept_place
  end

  test "event page: Check in keeps the place" do
    tournament = TournamentBuilder.build(players: 6, organizer: event_organizers(:standard_organizer),
                                         state: :registration_open)
    tournament.update!(start_time: 1.hour.from_now, end_time: 6.hours.from_now)
    player = tournament.event_participants.order(:created_at).first.player.user
    player.update!(password: "password123")
    use_phone_viewport(width: 390, height: 400) # the You card is the first one (2026-12-25): a low screen to scroll it
    sign_in_as(player)
    visit play_event_path(tournament.slug)
    find("[data-check-in-prompt-close]").click if page.has_selector?("[data-check-in-prompt-close]", wait: 1)

    scroll_to_and_mark("#you form[action$='check_in'] button")
    find("#you form[action$='check_in'] button").click

    assert_selector "#you", text: /Checked in/i
    assert_kept_place
  end

  # The called table leaves the grid for the Waiting box (by design); the page itself stays where it was.
  test "Judge Center: Call keeps the page where it was" do
    tournament, = running_tournament
    sign_in_as(users(:organizer_user))
    page.driver.browser.manage.window.resize_to(1280, 800)
    visit organizer_tournament_judge_calls_path(tournament)
    pod = tournament.rounds.sole.pods.order(:number).last
    page.execute_script(<<~JS, pod.id.to_s)
      [...document.querySelectorAll("[data-judge-open-call]")]
        .find((b) => b.form.querySelector("input[name=pod_id]").value === arguments[0]).dataset.keepMark = "x";
    JS
    place("[data-keep-mark]")
    find("[data-keep-mark]").click

    assert_selector "[data-judge-call]", minimum: 1
    assert_no_selector "#judge_table_pod_#{pod.id}"
    assert_kept_place
  end

  private

  def running_tournament
    tournament = TournamentBuilder.build(players: 8, organizer: users(:organizer_user).event_organizer)
    round = tournament.rounds.create!(type: SwissRound, number: 1)
    round.update!(published: true, started_at: 5.minutes.ago)
    player = first_seat_user(round)
    player.update!(password: "password123")
    [tournament, player]
  end

  def first_seat_user(round)
    round.reload.pods.order(:number).first.seatings.order(:order).first.event_participant.player.user
  end
end
