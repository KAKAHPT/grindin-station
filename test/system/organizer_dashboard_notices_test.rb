# frozen_string_literal: true

require "application_system_test_case"

# The notices are one bar with two halves (2026-12-16): Needs you's count red, What happened's yellow, neither
# in a circle, and opened, the lines stand loose on the page, with no box each (2026-12-23). A half with nothing
# to tell is hidden, and the whole bar when both are (no "Nothing waiting" lines).
class OrganizerDashboardNoticesTest < ApplicationSystemTestCase
  LINES = <<~JS
    [...document.querySelectorAll("[data-notes-list] :is([data-alert], .od3-li)")].filter((line) => line.offsetHeight).map((line) => {
      const s = getComputedStyle(line);
      return { bg: s.backgroundColor, edge: s.borderTopWidth, left: s.borderLeftWidth, shadow: s.boxShadow };
    })
  JS

  # The two halves of the bar and the colour of their counts.
  HALVES = {
    "dashboard_need_you" => "rgb(255, 107, 98)", "dashboard_happened_half" => "rgb(243, 207, 91)"
  }.freeze

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "opened, the lines are loose, with no box, on a phone and on a computer" do
    2.times { Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament) }

    [[393, 852], [360, 780], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      HALVES.each_key do |half|
        find_by_id(half).click
        assert_selector "##{half}[aria-expanded=true]"
        lines = page.evaluate_script(LINES)
        assert_operator lines.size, :>=, 1
        lines.each do |line|
          assert_equal({ "bg" => "rgba(0, 0, 0, 0)", "edge" => "0px", "left" => "0px", "shadow" => "none" }, line,
                       "a line of #{half} is in a box at #{width} px")
        end
      end
      padding = page.evaluate_script("getComputedStyle(document.querySelector('[data-organizer-alerts]')).padding")
      assert_equal "0px", padding
      assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                   page.evaluate_script("document.documentElement.scrollWidth"),
                   "the page scrolls sideways at #{width} px"
    end
  end

  test "Needs you counts in red and What happened in yellow, with no circle" do
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament)
    visit organizer_root_path

    HALVES.each do |half, colour|
      look = find("##{half} [data-notes-count]").evaluate_script(<<~JS)
        (({ color, backgroundColor }) => [color, backgroundColor])(getComputedStyle(this))
      JS
      assert_equal [colour, "rgba(0, 0, 0, 0)"], look
    end
  end

  test "with nothing to tell the bar is gone and the events come right under the counts" do
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)

    [[393, 852], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      assert_selector "[data-dashboard-events]"
      assert_no_selector "[data-dashboard-notes]", visible: :visible
      assert_no_text "Nothing waiting for you"
      gap = page.evaluate_script(<<~JS)
        document.querySelector("[data-dashboard-events]").getBoundingClientRect().top -
          document.querySelector("[data-dashboard-counts]").getBoundingClientRect().bottom
      JS
      assert_operator gap, :<=, 20, "an empty space stands where the notices were at #{width} px"
    end
  end

  test "clearing the last alert takes its half away at once" do
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament)
    use_phone_viewport(width: 393, height: 852)
    visit organizer_root_path
    find_by_id("dashboard_need_you").click
    assert_selector "[data-notes-list=needs] [data-alert]", count: 1

    find("[data-alert] [data-alert-dismiss]").click
    assert_no_selector "[data-alert]"
    assert_no_selector "[data-dashboard-notes]", visible: :visible
    assert_selector "#dashboard_need_you[data-empty] [data-notes-count]", text: "0", visible: :all
  end
end
