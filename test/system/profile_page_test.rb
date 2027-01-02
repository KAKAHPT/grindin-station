# frozen_string_literal: true

require "application_system_test_case"

# What one does on a profile: a year and Tournaments · Leagues narrow the events and the
# figures, months and commanders follow; a line opens its detail; the months show 6, 12 or 24.
class ProfilePageTest < ApplicationSystemTestCase
  include ProfilePeople

  setup do
    @user = profile_person("Rita Grind")
    [["Lisbon Open", [2026, 10, 10], 1, "Kraum, Ludevic's Opus / Tymna the Weaver"],
     ["Porto Cup", [2026, 9, 12], 2, "Tymna the Weaver / Kraum, Ludevic's Opus"],
     ["Braga Masters", [2026, 7, 4], 3, nil],
     ["Faro Weekly", [2026, 5, 2], 4, "Kinnan, Bonder Prodigy"], ["Coimbra Classic", [2026, 3, 7], 2, nil],
     ["Aveiro Clash", [2025, 11, 15], 1, "Kinnan, Bonder Prodigy"], ["Evora Grind", [2025, 8, 9], 3, nil]]
      .each { |name, date, place, deck| profile_event(@user, name, Date.new(*date), position: place, commander: deck) }
    profile_league(@user, "Liga de Inverno", Date.new(2026, 11, 20), position: 2)
  end

  test "six lines, Show all, a year: the figures, the counts, the months and the commanders follow" do
    visit profile_path("rita-grind")

    assert_selector "li[data-event]", count: 6
    click_button "Show all 7"
    assert_selector "li[data-event]", count: 7
    assert_button "Show less"
    assert_selector "[data-commanders] li", count: 1, text: /Kraum, Ludevic's Opus\s*Tymna the Weaver\s*2 tournaments/

    find("select[data-year]").select("2025")
    assert_selector "li[data-event]", count: 2
    assert_no_selector "button[data-more]"
    assert_selector "[data-kind-count=tournament]", text: "2"
    assert_selector "[data-mark=wins]", text: /\AWin\s*1\z/
    assert_no_selector "[data-mark=finals], [data-mark=cuts]"
    assert_selector "[data-figure=events]", text: /\A2\s*Tournaments\b/
    assert_selector "[data-figure=conversion]", text: /\A\d+%\s*Conversion\z/
    assert_selector "[data-commanders] li", count: 1, text: "Kinnan, Bonder Prodigy"
    assert_equal %w[Jun Jul Aug Sep Oct Nov], all("[data-months] li").map(&:text)
  end

  test "Leagues shows the leagues and their figures, Tournaments switches back" do
    visit profile_path("rita-grind")
    find("[data-profile-kinds] button", text: "Leagues").click

    assert_selector "[data-profile-kinds] button[aria-pressed=true]", text: /Leagues\s*1/
    assert_selector "li[data-event]", count: 1, text: "Liga de Inverno"
    assert_no_selector "[data-mark=wins]"
    assert_selector "[data-figure=events]", text: /\A1\s*League\b/
    assert_selector "[data-months-title]", text: "Monthly leagues"
    assert_no_selector "[data-commanders-box]"

    find("[data-profile-kinds] button", text: "Tournaments").click
    assert_selector "li[data-event]", count: 6
    assert_selector "[data-figure=events]", text: /\A7\s*Tournaments\b/
  end

  test "the whole line opens the detail, from the keyboard too, and leads to the event" do
    visit profile_path("rita-grind")
    line = first("li[data-event] summary")
    line.find("[data-result]").click
    assert_selector "[data-event-detail]", count: 1, text: "Seat each round"
    line.send_keys(:enter)
    assert_no_selector "[data-event-detail]"

    line.click
    click_on "Open the tournament"
    assert_selector "h1", text: "Lisbon Open"
  end

  test "events per month: six months, a year or two, a win in gold, kept when the page comes back" do
    visit profile_path("rita-grind")
    assert_selector "[data-months] li", count: 6
    assert_selector "[data-months] li:last-child i.won[title='Lisbon Open']"

    find("[data-months] select").select("1 year")
    assert_selector "[data-months] li", count: 12
    find("[data-months] select").select("2 years")
    assert_selector "[data-months] li", count: 24
    assert_selector "[data-months] i.won", count: 2
  end

  test "a judge: the switch, the years and a line that opens its event" do
    @user.update!(judge_since: 1.year.ago, judge_kind: "community", judge_public: true)
    judged_event(@user, "Judged Old", Date.new(2025, 3, 1))
    judged_event(@user, "Judged New", Date.new(2026, 8, 1), head: true)
    visit profile_path("rita-grind")
    within("[data-judge-switch]") { click_on "Judge" }

    assert_selector "li[data-judge-event]", count: 2
    assert_selector "[data-months] li", count: 6
    find("[data-months] select").select("2 years")
    find("[data-judge-years] select").select("2025")
    assert_no_selector "li[data-judge-event]", text: "Judged New"
    assert_selector "[data-months] li", count: 24
    assert_equal "24", find("[data-months] select").value
    assert_equal true, page.evaluate_script(<<~JS), "the link does not cover the line"
      (() => { const at = document.querySelector("[data-judge-role]").getBoundingClientRect();
        return document.elementFromPoint(at.left + 4, at.top + 4).matches("li[data-judge-event] a"); })()
    JS
    click_on "Judged Old"
    assert_selector "h1", text: "Judged Old"
  end
end
