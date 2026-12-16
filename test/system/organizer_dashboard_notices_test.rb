# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-16: Needs you and What happened need no box. Each notice shows at the top as a card of its own, like
# the Judge Center's calls, and with nothing to tell nothing shows (no box, no "Nothing waiting" lines).
class OrganizerDashboardNoticesTest < ApplicationSystemTestCase
  SEEN = <<~JS
    (() => {
      const act = document.querySelector(".od3-act");
      const style = getComputedStyle(act);
      const cards = [...act.querySelectorAll("[data-alert], [data-dashboard-happened] li")].map((card) => {
        const s = getComputedStyle(card);
        const r = card.getBoundingClientRect();
        return { bg: s.backgroundColor, radius: parseFloat(s.borderTopLeftRadius), edge: s.borderTopWidth,
                 top: r.top, bottom: r.bottom };
      });
      return { bg: style.backgroundColor, border: style.borderTopWidth, shadow: style.boxShadow,
               blur: style.backdropFilter, cards };
    })()
  JS

  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    sign_in_as users(:organizer_user)
  end

  test "each notice is a card of its own with no box around them, on a phone and on a computer" do
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament)

    [[393, 852], [360, 780], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      assert_selector "[data-alert]"
      assert_selector "[data-dashboard-happened] [data-act-group]"

      seen = page.evaluate_script(SEEN)
      assert_equal "rgba(0, 0, 0, 0)", seen["bg"], "the activity still has a box at #{width} px"
      assert_equal "0px", seen["border"], "the activity still has an edge at #{width} px"
      assert_equal "none", seen["shadow"]
      assert_equal "none", seen["blur"]

      cards = seen["cards"]
      assert_operator cards.size, :>=, 2
      cards.each do |card|
        assert_not_equal "rgba(0, 0, 0, 0)", card["bg"], "a notice is not a card of its own at #{width} px"
        assert_operator card["radius"], :>=, 10
        assert_equal "1px", card["edge"]
      end
      cards.each_cons(2) do |above, below|
        assert_operator below["top"] - above["bottom"], :>=, 6, "two notices touch at #{width} px"
      end
      wide = page.evaluate_script("document.documentElement.scrollWidth")
      assert_equal page.evaluate_script("document.documentElement.clientWidth"), wide,
                   "the page scrolls sideways at #{width} px"
    end
  end

  test "with nothing to tell nothing shows, and Up next comes right under the figures" do
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)

    [[393, 852], [1280, 960]].each do |width, height|
      use_phone_viewport(width: width, height: height)
      visit organizer_root_path
      assert_selector "[data-dashboard-up-next]"
      assert_no_selector ".od3-act", visible: :visible
      assert_no_text "Nothing waiting for you"
      assert_no_text "Nothing new in the last day"
    end

    use_phone_viewport(width: 393, height: 852)
    visit organizer_root_path
    gap = page.evaluate_script(<<~JS)
      document.querySelector("[data-dashboard-up-next]").getBoundingClientRect().top -
        document.querySelector("[data-dashboard-counters]").getBoundingClientRect().bottom
    JS
    assert_operator gap, :<=, 20, "an empty space stands where the activity was"
  end

  test "clearing the last notice takes the activity away at once" do
    ActivityDismissal.dismiss!(users(:organizer_user), "all", now: 1.second.from_now)
    Notification.create!(user: users(:organizer_user), kind: "judge_call", subject: @tournament)
    use_phone_viewport(width: 393, height: 852)
    visit organizer_root_path
    assert_selector ".od3-act [data-alert]", count: 1

    find("[data-alert] [data-alert-dismiss]").click
    assert_no_selector "[data-alert]"
    assert_no_selector ".od3-act", visible: :visible
    assert_selector "[data-counter=need_you] b", text: "0"
  end
end
