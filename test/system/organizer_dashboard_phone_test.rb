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

  test "on a computer Create sits beside Up next and each row shows its players" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    assert_selector "[data-dashboard-create] a.od-new", count: 3
    edges = page.evaluate_script(<<~JS)
      (() => { const up = document.querySelector("[data-dashboard-up-next]").getBoundingClientRect();
               const create = document.querySelector("[data-dashboard-create]").getBoundingClientRect();
               return [Math.round(up.right), Math.round(create.left), Math.round(up.top), Math.round(create.top)] })()
    JS
    assert_operator edges[1], :>, edges[0], "Create sits to the right of Up next"
    assert_equal edges[2], edges[3], "Create starts level with Up next"
    assert_selector "[data-event='#{tournament.id}'] [data-players]", text: /4 players/
    assert_selector "[data-event='#{tournament.id}'] [data-next-step]"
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
end
