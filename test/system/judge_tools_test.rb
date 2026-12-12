# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center tools in a real browser (2026-12-12): the seat's ⋯ menu (one open at a time, closed by a tap
# outside or Escape, a sheet from the bottom on a phone), a note written from it, a live refresh that keeps an open
# menu and an open sheet, and the deck check's clock and Problem found.
class JudgeToolsTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    sign_in_as(users(:organizer_user))
  end

  teardown { page.driver.browser.manage.window.resize_to(1280, 960) }

  test "one seat menu at a time, closed by a click outside or Escape" do
    visit organizer_tournament_judge_calls_path(@tournament)
    menus = all("[data-seat-menu]")
    assert_equal 8, menus.size

    menus[0].find("summary").click
    assert_selector "[data-seat-menu][open]", count: 1
    within(menus[0]) { ["Give penalty", "Deck check", "Write a note"].each { |label| assert_link label } }

    menus[4].find("summary").click # the other table: the open list covers the seats under it
    assert_selector "[data-seat-menu][open]", count: 1
    assert menus[4][:open]

    find("h1, h2", match: :first).click
    assert_no_selector "[data-seat-menu][open]"

    menus[2].find("summary").click
    assert_selector "[data-seat-menu][open]"
    find("body").send_keys(:escape)
    assert_no_selector "[data-seat-menu][open]"
  end

  test "on a phone the menu is a sheet from the bottom with large rows" do
    page.driver.browser.manage.window.resize_to(390, 844)
    visit organizer_tournament_judge_calls_path(@tournament)
    first("[data-seat-menu] summary").click

    panel = "[data-seat-menu][open] .seat-menu-panel"
    assert_equal "fixed", style(panel, "position")
    gap = page.evaluate_script("innerHeight - document.querySelector('#{panel}').getBoundingClientRect().bottom")
    assert_operator gap, :<, 1
    assert_equal "16px", style("#{panel} > a", "fontSize")
    assert page.evaluate_script("document.documentElement.scrollWidth <= innerWidth"), "nothing scrolls sideways"
  end

  test "a note written from the menu shows in the player's sheet, and a refresh keeps the sheet open" do
    visit organizer_tournament_judge_calls_path(@tournament)
    first("[data-seat-menu] summary").click
    click_link "Write a note"

    within("turbo-frame#modal") do
      fill_in "note[body]", with: "Shuffled the graveyard by mistake."
      click_button "Save note"
      assert_selector "[data-judge-note]", text: "Shuffled the graveyard by mistake."
    end

    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.6
    assert_selector "turbo-frame#modal [data-judge-sheet]"
  end

  test "an open menu stays open when the page refreshes itself" do
    visit organizer_tournament_judge_calls_path(@tournament)
    first("[data-seat-menu] summary").click
    page.execute_script("window.keptTables = document.querySelector('[data-judge-tables]'); " \
                        "Turbo.session.refresh(location.href)")
    sleep 0.6
    # Morphed in place: the same element, not drawn again.
    assert page.evaluate_script("window.keptTables === document.querySelector('[data-judge-tables]')")
    assert_selector "[data-seat-menu][open]", count: 1
  end

  test "the deck check's clock runs and Problem found asks what was wrong" do
    visit organizer_tournament_judge_calls_path(@tournament)
    first("[data-seat-menu] summary").click
    click_link "Deck check"

    within("turbo-frame#modal") do
      assert_selector "[data-deck-check-clock] b", text: "0:00"
      assert_selector "[data-deck-check-clock] b", text: /0:0[1-9]/, wait: 3
      assert_button "Save"
      find(".check-choice-problem").click
      assert_button "Save and give a penalty"
      assert page.evaluate_script("document.querySelector('[data-deck-check-target=body]').required")
    end
  end

  private

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
