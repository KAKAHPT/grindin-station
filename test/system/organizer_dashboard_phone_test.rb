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

  test "on a computer the New buttons sit under the banner and each row shows its players" do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
    visit organizer_root_path

    assert_selector "[data-dashboard-create] a.od-new", count: 3
    gap = page.evaluate_script(<<~JS)
      (() => { const box = document.querySelector("[data-dashboard-create]").getBoundingClientRect();
               const last = [...document.querySelectorAll("[data-dashboard-create] a")].pop().getBoundingClientRect();
               return Math.round(box.right - last.right) })()
    JS
    assert_equal 0, gap, "the New buttons sit at the right end"
    assert_no_selector ".od-create-menu", visible: :visible
    assert_selector "[data-event='#{tournament.id}'] [data-players]", text: /4 players/
    assert_selector "[data-event='#{tournament.id}'] [data-next-step]"
  end
end
