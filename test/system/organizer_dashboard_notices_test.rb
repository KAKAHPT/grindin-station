# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-16 (option A of the TopDeck-like panel): the notices are one bar with two halves. Opened, each notice
# is a card of its own, like the Judge Center's calls; a half with nothing to tell is hidden, and the whole bar when
# both are (no "Nothing waiting" lines).
class OrganizerDashboardNoticesTest < ApplicationSystemTestCase
  CARDS = <<~JS
    [...document.querySelectorAll("[data-notes-list=needs] [data-alert]")].map((card) => {
      const s = getComputedStyle(card);
      const r = card.getBoundingClientRect();
      return { bg: s.backgroundColor, radius: parseFloat(s.borderTopLeftRadius), edge: s.borderTopWidth,
               top: r.top, bottom: r.bottom };
    })
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "opened, each alert is a card of its own, on a phone and on a computer" do
    2.times { Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament) }

    [[393, 852], [360, 780], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      find_by_id("dashboard_need_you").click

      cards = page.evaluate_script(CARDS)
      assert_equal 2, cards.size
      cards.each do |card|
        assert_not_equal "rgba(0, 0, 0, 0)", card["bg"], "an alert is not a card of its own at #{width} px"
        assert_operator card["radius"], :>=, 10
        assert_equal "1px", card["edge"]
      end
      assert_operator cards[1]["top"] - cards[0]["bottom"], :>=, 6, "two alerts touch at #{width} px"
      assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                   page.evaluate_script("document.documentElement.scrollWidth"),
                   "the page scrolls sideways at #{width} px"
    end
  end

  test "with nothing to tell the bar is gone and the events come right under the head" do
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)

    [[393, 852], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      assert_selector "[data-dashboard-events]"
      assert_no_selector "[data-dashboard-notes]", visible: :visible
      assert_no_text "Nothing waiting for you"
      gap = page.evaluate_script(<<~JS)
        document.querySelector("[data-dashboard-events]").getBoundingClientRect().top -
          document.querySelector("[data-dashboard-head]").getBoundingClientRect().bottom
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
