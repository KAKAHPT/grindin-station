# frozen_string_literal: true

require "application_system_test_case"

# The Judge Center tools in a real browser (2026-12-12): the seat's ⋯ menu (one open at a time, closed by a tap
# outside or Escape, a sheet from the bottom on a phone), a note written from it, a live refresh that keeps an open
# menu and an open sheet, and the deck check's clock and Problem found.
class JudgeToolsTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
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

    page.driver.browser.action.move_to_location(195, 60).click.perform # a tap on the shade above the sheet
    assert_no_selector "[data-seat-menu][open]"
    assert_not page.evaluate_script("document.documentElement.classList.contains('seat-menu-open')"), "the page scrolls"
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

  test "a penalty taken back leaves the player's sheet at once" do
    player = @tournament.event_participants.first
    Infraction.create!(event: @tournament, player: player.player, description: "x", penalty: "warning")
    visit organizer_tournament_judge_calls_path(@tournament)
    first("a", text: player.name).click
    within("turbo-frame#modal") do
      find("a[href*='tab=penalties']").click
      assert_selector "[data-sheet-penalty]", count: 1
      accept_confirm { click_button "Take back" }

      assert_no_selector "[data-sheet-penalty]"
      assert_selector "[data-judge-sheet]"
    end
    assert_empty @tournament.infractions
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

  test "another judge's change never closes an open dialog nor loses what this judge typed or picked" do
    visit organizer_tournament_judge_calls_path(@tournament)
    find("[data-judge-add-call] summary").click
    within("[data-judge-add-call]") { find("select:first-of-type option:nth-child(2)", match: :first).select_option }
    picked = page.evaluate_script("document.querySelector('[data-judge-add-call] select').value")
    find("[data-message-open=team]").click
    within("dialog[data-message-dialog=team]") { find("textarea").fill_in(with: "Need help at table 2") }

    live_refresh
    assert page.evaluate_script("document.querySelector('dialog[data-message-dialog=team]').open"), "dialog stays open"
    assert_equal "Need help at table 2",
                 page.evaluate_script("document.querySelector('dialog[data-message-dialog=team] textarea').value")
    assert page.evaluate_script("document.querySelector('[data-judge-add-call]').open"), "Add call stays open"
    assert_equal picked, page.evaluate_script("document.querySelector('[data-judge-add-call] select').value")
  end

  test "a judge's own action still redraws the page as the server sends it" do
    visit organizer_tournament_judge_calls_path(@tournament)
    find("[data-judge-add-call] summary").click
    page.execute_script("Turbo.visit(location.href, { action: 'replace' })")
    assert_no_selector "[data-judge-add-call][open]"
  end

  test "a menu with no room under it opens upwards, whole, on a short screen" do
    page.driver.browser.manage.window.resize_to(1280, 700)
    visit organizer_tournament_judge_calls_path(@tournament)
    last = all("[data-seat-menu]").last
    last.find("summary").click
    assert_selector "[data-seat-menu][open][data-up]", count: 1 # opens upwards
    within(last) { click_link "Write a note" }
    assert_selector "turbo-frame#modal [data-judge-note-form]"
  end

  test "an open menu keeps its own player when a table above leaves the grid for a call" do
    visit organizer_tournament_judge_calls_path(@tournament)
    second_table = all("[data-judge-table]")[1]
    second_table.first("[data-seat-menu] summary").click
    name = find("[data-seat-menu][open] .seat-menu-head").text

    first_pod = @tournament.rounds.first.pods.order(:number).first
    JudgeCalls::Open.call(event: @tournament, pod: first_pod, reason: "Rules question")
    live_refresh
    assert_selector "[data-judge-call-clock]", minimum: 1

    within("[data-seat-menu][open]", match: :first) { assert_selector ".seat-menu-head", text: name }
    assert_selector "[data-seat-menu][open]", count: 1
  end

  test "Escape never throws away what a judge typed" do
    visit organizer_tournament_judge_calls_path(@tournament)
    first("[data-seat-menu] summary").click
    click_link "Write a note"
    box = find("turbo-frame#modal textarea")
    box.fill_in(with: "Half a sentence")
    box.send_keys(:escape)
    assert_selector "turbo-frame#modal [data-judge-sheet]"
    assert_equal "Half a sentence", find("turbo-frame#modal textarea").value

    find("turbo-frame#modal textarea").fill_in(with: "")
    find("turbo-frame#modal textarea").send_keys(:escape)
    assert_no_selector "turbo-frame#modal [data-judge-sheet]"
  end

  test "Enter in the empty search of Message the team chooses nobody" do
    judge = User.create!(name: "Other Judge", email_address: "oj-#{SecureRandom.hex(3)}@example.com",
                         password: "password123")
    EventStaff.create!(event: @tournament, user: judge, role: "judge")
    visit organizer_tournament_judge_calls_path(@tournament)
    find("[data-message-open=team]").click
    within("dialog[data-message-dialog=team]") do
      find("input[data-message-search]").send_keys(:enter)
      assert_no_selector "[data-message-chosen]"
    end
  end

  test "another tournament's Judge Center starts clean: no search, no open sheet from the first" do
    other = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    other.rounds.create!(type: SwissRound, number: 1).update!(published: true, started_at: Time.current)
    visit organizer_tournament_judge_calls_path(@tournament)
    find_field(type: "search").fill_in(with: "Jogador 1")
    first("[data-seat-menu] summary").click
    click_link "Player sheet"
    assert_selector "turbo-frame#modal [data-judge-sheet]"

    page.execute_script("Turbo.visit('#{organizer_tournament_judge_calls_path(other)}')")
    assert_current_path organizer_tournament_judge_calls_path(other)
    assert_no_selector "turbo-frame#modal [data-judge-sheet]"
    assert_equal "", find_field(type: "search").value
  end

  test "a live refresh never shows a call's clock back at 0:00" do
    pod = @tournament.rounds.first.pods.order(:number).first
    JudgeCalls::Open.call(event: @tournament, pod: pod, reason: "Rules question")
    JudgeCall.update_all(created_at: 3.minutes.ago, updated_at: 3.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    visit organizer_tournament_judge_calls_path(@tournament)
    assert_selector "[data-judge-call-clock]", text: /\A3:0\d\z/

    page.execute_script(<<~JS)
      document.addEventListener("turbo:morph", () => {
        window.seenAfterMorph = document.querySelector("[data-judge-call-clock]").textContent;
      }, { once: true });
    JS
    live_refresh
    # Wait for the morph itself, not a fixed time: under a loaded test run it can take longer than the sleep.
    seen = nil
    Timeout.timeout(Capybara.default_max_wait_time) do
      sleep 0.1 until (seen = page.evaluate_script("window.seenAfterMorph"))
    end
    assert_match(/\A3:0\d\z/, seen)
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

  # A refresh as another judge's change sends it (the page's turbo stream), then the morph has time to land.
  def live_refresh
    page.execute_script("Turbo.session.refresh(location.href)")
    sleep 0.8
  end

  def style(selector, property)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).#{property}")
  end
end
