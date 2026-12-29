# frozen_string_literal: true

require "application_system_test_case"

# The Team page of the account and the team beside the name, as people use them on a phone and on a computer.
class TeamPageSystemTest < ApplicationSystemTestCase
  LONG = "The Lisbon Lords of the Stack"

  setup do
    Capybara.reset_sessions!
    @captain = users(:player_one)
    @member = users(:player_two)
    @team = Team.create!(name: LONG, owner: @captain)
    [@captain, @member].each { |user| @team.memberships.create!(user: user, status: "accepted") }
    @team.memberships.create!(user: users(:player_three), status: "requested")
  end

  test "on a phone the captain answers, removes after the site's question, and nothing passes the edge" do
    use_phone_viewport(width: 360)
    sign_in(@captain)
    %w[en pt es].each do |locale|
      visit account_path(section: "team", locale: locale)
      assert_selector "[data-team-members] li", count: 2
      assert_empty past_the_edge, locale
    end
    visit account_path(section: "team", locale: "en")
    tops = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-team-request-row] form")].map((form) => form.getBoundingClientRect().top)
    JS
    assert_equal 1, tops.uniq.size, "Decline and Accept stand side by side"
    page.execute_script("scrollTo(0, 200)")
    click_on "Accept"
    assert_selector "[data-team-members] li", count: 3
    assert_operator page.evaluate_script("scrollY"), :>, 0, "the page stays where it was"
    find("[aria-label='Remove: #{@member.display_name}']").click
    assert_selector "dialog[open]", text: "Remove #{@member.display_name}?"
    find("dialog[open] button", exact_text: "Remove").click
    assert_selector "[data-team-members] li", count: 2
    assert_nil @member.reload.team
  end

  test "the switch acts at once and stays" do
    sign_in(@captain)
    visit account_path(section: "team")
    find("[data-team-shown] [role=switch][aria-checked=true]").click
    assert_selector "[data-team-shown] [role=switch][aria-checked=false]"
    assert_not @captain.reload.show_team?
  end

  test "the team's name on a profile opens the window, and a member's row leads to their profile" do
    visit profile_path(@captain.handle)
    find("button[data-team]").click
    within("dialog[data-team-window]") do
      assert_text "2 of 5 players"
      find(".close-x").click
    end
    assert_no_selector "dialog[data-team-window]"
    find("button[data-team]").click
    find("dialog[data-team-window] li:last-child .row-hit").click
    assert_current_path profile_path(@member.handle), ignore_query: true
  end

  test "in the standings the team is beside the name; in the tables and on a phone it goes under it, whole names" do
    event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @captain.update!(name: "Pedro Albuquerque", pronouns: "they_them")
    event.event_participants.first.player.update!(user: @captain)
    event.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: 5.minutes.ago)

    page.driver.browser.manage.window.resize_to(1280, 900)
    visit play_standings_path(event.slug)
    name, team = places
    assert_operator team["top"], :<, name["bottom"], "on the name's line"
    assert name["whole"], "the name is whole"
    visit play_pairings_path(event.slug)
    name, team = places
    assert_operator team["top"], :>=, name["bottom"] - 1, "under the name"
    assert name["whole"] && team["whole"], "the name and the team are whole"
    use_phone_viewport(width: 360)
    [play_standings_path(event.slug), play_pairings_path(event.slug)].each do |path|
      visit path
      name, team = places
      assert_operator team["top"], :>=, name["bottom"] - 1, "under the name"
      assert name["whole"], "the name is whole"
      assert_empty past_the_edge
    end
  end

  private

  def places
    assert_selector "[data-who-team]"
    page.evaluate_script(<<~JS)
      ((team) => [team.parentElement.querySelector(".sx-name"), team].map((el) => {
        const box = el.getBoundingClientRect()
        return { top: box.top, bottom: box.bottom, whole: el.scrollWidth <= el.clientWidth }
      }))(document.querySelector("[data-who-team]"))
    JS
  end

  def past_the_edge
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("main *")].filter((el) => el.checkVisibility() && !el.closest("dialog, picture, .overflow-x-auto"))
        .filter((el) => el.getBoundingClientRect().right > document.documentElement.clientWidth + 1)
        .map((el) => el.tagName + "." + el.className)
    JS
  end

  def sign_in(user)
    visit new_session_path
    fill_in "session[email_address]", with: user.email_address
    fill_in "session[password]", with: "password123"
    find("form [type=submit]", match: :first).click
    assert_no_current_path new_session_path
  end
end
