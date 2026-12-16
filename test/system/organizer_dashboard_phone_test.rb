# frozen_string_literal: true

require "application_system_test_case"

# Organizer mode's dashboard on a phone (owner, 2026-12-05; timeline cards since 2026-12-07): a long event name in Up
# next is cut short inside its card, so the card stays inside the screen instead of running past the right edge. On a
# computer (option E2, 2026-12-07) the New buttons sit beside Up next and each row shows its players column.
class OrganizerDashboardPhoneTest < ApplicationSystemTestCase
  test "on a phone a long event name keeps the Up next card inside the dashboard" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    tournament.update!(name: "Torneio de Inverno de Commander Competitivo · Edição Especial de Lisboa 2026")
    sign_in_as users(:organizer_user)
    use_phone_viewport
    visit organizer_root_path
    assert_selector "[data-dashboard-up-next] [data-event='#{tournament.id}']"

    edges = page.evaluate_script(<<~JS)
      [document.querySelector("[data-organizer-dashboard]").getBoundingClientRect().right,
       document.querySelector("[data-dashboard-up-next]").getBoundingClientRect().right,
       document.querySelector("[data-dashboard-up-next] [data-event='#{tournament.id}']").getBoundingClientRect().right]
    JS
    assert_operator edges[1], :<=, edges[0] + 0.5, "the Up next card runs past the dashboard's right edge"
    assert_operator edges[2], :<=, edges[1] + 0.5, "the event's card runs past Up next's right edge"
    assert page.evaluate_script(<<~JS), "the long name is not cut short"
      (() => { const n = document.querySelector("[data-event='#{tournament.id}'] .od-ev"); return n.scrollWidth > n.clientWidth })()
    JS
  end

  test "on a computer each Up next row shows its players and Create opens its list from the top bar" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    assert_selector "[data-event='#{tournament.id}'] [data-players]", text: /4 players/
    assert_selector "[data-event='#{tournament.id}'] [data-next-step]"
    open_create_menu
    find("[data-dashboard-create] a[data-create-kind=tournaments]").click
    assert_current_path new_organizer_tournament_path
  end

  test "on a phone Create sits in the top bar and its list stays on the screen and closes on a tap outside" do
    sign_in_as users(:organizer_user)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_root_path

    open_create_menu
    box = page.evaluate_script(<<~JS)
      (() => { const r = document.querySelector("[data-dashboard-create] .hero-menu-panel").getBoundingClientRect();
               return [r.left, r.right, document.documentElement.clientWidth] })()
    JS
    assert_operator box[0], :>=, 0, "the list starts on the screen"
    assert_operator box[1], :<=, box[2], "the list ends on the screen"
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth"), "the page scrolls sideways"
    assert page.evaluate_script(<<~JS), "Create covers the organizer's name"
      (() => { const n = document.querySelector(".od3-name").getBoundingClientRect();
               const c = document.querySelector("[data-dashboard-create] summary").getBoundingClientRect();
               return c.left >= n.right })()
    JS
    # A tap outside the list (Up next's title; the activity now sits under the bar, beneath the open list).
    find("[data-dashboard-up-next] h2.od-label").click
    assert_no_selector "[data-dashboard-create] a[data-create-kind]", visible: :visible
  end

  test "on a phone the Filter button opens a small menu and the pick narrows the activity" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: tournament)
    sign_in_as users(:organizer_user)
    use_phone_viewport(width: 390, height: 844)
    visit organizer_root_path

    assert_no_selector "[data-act-filter-menu]", visible: :visible
    find("[data-act-filter-toggle]").click
    assert_selector "[data-act-filter-menu] [data-act-filter]", visible: :visible, count: 5
    find("[data-act-filter=players]").click

    assert_no_selector "[data-act-filter-menu]", visible: :visible
    assert_selector "[data-act-filter-toggle]", text: "Registrations"
    assert_no_selector "#organizer_alerts", visible: :visible
    assert_selector "[data-dashboard-happened] [data-act-group=players]", visible: :visible
    assert_no_selector "[data-dashboard-happened] [data-act-group]:not([data-act-group=players])", visible: :visible

    find("[data-act-filter-toggle]").click
    find("body").send_keys(:escape)
    assert_no_selector "[data-act-filter-menu]", visible: :visible
  end

  private

  def open_create_menu
    create = find("[data-dashboard-profile] [data-dashboard-create] summary")
    assert_operator create.evaluate_script("this.getBoundingClientRect().top"), :<,
                    find("[data-dashboard-counters]").evaluate_script("this.getBoundingClientRect().top"),
                    "Create is above the counters"
    create.click
    assert_selector "[data-dashboard-create] a[data-create-kind]", count: 3, visible: :visible
  end
end
