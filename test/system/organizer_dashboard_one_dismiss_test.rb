# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-16: the activity has no titles (Activity, Needs you, What happened). One Dismiss all stands beside the
# Filter and clears what the filter shows; the Need you figure follows.
class OrganizerDashboardOneDismissTest < ApplicationSystemTestCase
  TITLES = [/\AActivity/, /\ANeeds you/, /\AWhat happened/].freeze
  HEAD = <<~JS
    (() => {
      const box = (el) => el.getBoundingClientRect();
      const all = box(document.querySelector("[data-act-dismiss-all]"));
      const filter = box(document.querySelector("[data-act-filter-toggle]"));
      return { same_line: Math.abs(all.top - filter.top) < 12, apart: filter.left - all.right,
               wide: document.documentElement.scrollWidth - document.documentElement.clientWidth };
    })()
  JS

  setup do
    tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: tournament)
    sign_in_as users(:organizer_user)
  end

  test "no titles, and Dismiss all beside the Filter on one line, on phones and a computer" do
    [[393, 852], [360, 780], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      assert_selector "[data-alert]"
      assert_no_selector ".od3-act h2"
      TITLES.each { |title| assert_no_selector ".od3-act", text: title }
      head = page.evaluate_script(HEAD)
      assert head["same_line"], "Dismiss all and the Filter are not on one line at #{width} px"
      assert_operator head["apart"], :>, 0
      assert_equal 0, head["wide"], "the page scrolls sideways at #{width} px"
    end
  end

  test "with Needs you picked, Dismiss all clears the alerts and leaves What happened" do
    use_phone_viewport(width: 393, height: 852)
    visit organizer_root_path
    find("[data-act-filter-toggle]").click
    find("[data-act-filter=needs]").click
    find("[data-act-dismiss-all]").click

    assert_no_selector "[data-alert]"
    assert_selector "[data-counter=need_you] b", text: "0"
    find("[data-act-filter-toggle]").click
    find("[data-act-filter=all]").click
    assert_selector "[data-dashboard-happened] [data-act-group]"
  end
end
