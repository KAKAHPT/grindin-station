# frozen_string_literal: true

require "application_system_test_case"

# What can be done with a player is behind one ⋯ per row (2026-12-25), with the site's own question
# before a drop.
class RosterRowMenuTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "on a computer the last row's menu shows whole, and Drop asks first" do
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    row = all("[data-roster-rows] tr[id^=event_participant_]").last
    row.find("[data-row-menu] summary").click
    assert_menu_in_sight(row)

    row.find("[data-row-act=stats]").click
    assert_selector "#stats_#{row[:id]}", text: "Beaten"
    row.find("[data-row-menu] summary").click

    dismiss_confirm { row.find("[data-row-act=drop]").click }
    assert_equal 4, @tournament.event_participants.playing.count
    row.find("[data-row-menu] summary").click
    accept_confirm { row.find("[data-row-act=drop]").click }
    assert_selector "[data-roster-rows] tr[id^=event_participant_]", count: 3 # out before the start leaves the list
    assert_equal 3, @tournament.event_participants.playing.count
  end

  test "on a phone it is a sheet from the bottom and nothing goes past the screen" do
    use_phone_viewport
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    row = first("[data-roster-rows] tr[id^=event_participant_]")
    row.find("[data-row-menu] summary").click
    assert_menu_in_sight(row)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    row.find("[data-row-act=check_in]").click
    word = find("##{row[:id]} [data-row-phone] .desk-word", exact_text: "Checked in")
    assert_equal "rgba(155, 216, 179, 1)", word.style("color")["color"]
    assert_no_selector "##{row[:id]}", text: "Not checked in"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
  end

  private

  # Each action is what a finger on it would press.
  def assert_menu_in_sight(row)
    row.find("[data-row-menu] .seat-menu-panel")
    deadline = 3.seconds.from_now
    sleep 0.05 until covered(row).empty? || Time.current > deadline # it turns upwards just after it opens
    assert_empty covered(row)
  end

  def covered(row)
    page.evaluate_script(<<~JS, row)
      [...arguments[0].querySelectorAll("[data-row-act]")].filter((item) => {
        const box = item.getBoundingClientRect();
        return !item.contains(document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2));
      }).map((item) => item.textContent.trim())
    JS
  end
end
