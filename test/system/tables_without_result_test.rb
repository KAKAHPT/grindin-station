# frozen_string_literal: true

require "application_system_test_case"

# The lists over the Judge Center's tables in a browser: they filter in place together with the search, the choice stays
# through a refresh and a reload, and a table marked with nobody at it leaves when its result comes.
class TablesWithoutResultSystemTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper

  # The browser is the next test's too: it goes back to its own size.
  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  setup do
    @event = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: (@round.duration + 370.seconds).ago)
    @pods = @round.pods.order(:number).to_a
    Results::Apply.call(pod: @pods[0], type: "Draw")
    clear_enqueued_jobs
    use_phone_viewport
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_judge_calls_path(@event)
  end

  test "the list filters with the search, keeps through a reload, and says when it is empty" do
    assert_tables 1, 2, 3, 4
    assert_no_selector "[data-judge-nobody]"
    pick "No result 3"
    assert_tables 2, 3, 4
    assert_selector "[data-judge-nobody]", count: 3
    assert_no_selector "[data-judge-table] [data-judge-open-call]"

    # Names of one table each: "Player 1" is found in "Player 12" too.
    { 0 => "Zebedeu", 2 => "Xavier" }.each do |table, name|
      @pods[table].event_participants.first.player.update!(user: nil, guest_name: name)
    end
    refresh
    find("[data-judge-search]").fill_in with: "xavier"
    assert_tables 3
    find("[data-judge-search]").fill_in with: "Zebedeu"
    assert_text "No table here has that name or number."
    find("[data-judge-search]").fill_in with: ""
    assert_tables 2, 3, 4

    refresh
    assert_tables 2, 3, 4
    assert_selector "[data-judge-views] button[aria-pressed=true]", count: 1, text: "No result 3"
    pick "Extra time 0"
    assert_text "No table is on extra time."
    pick "All 4"
    assert_tables 1, 2, 3, 4
  end

  test "nobody at a table: said in place, undone, and the page stays where it was" do
    pick "No result 3"
    page.execute_script("document.querySelector('[data-judge-table=\"4\"]').scrollIntoView({ behavior: 'instant' })")
    within("[data-judge-table='4']") { click_button "Nobody at the table" }

    assert_selector "[data-judge-table='4'] [data-judge-nobody-here]", text: "Players told just now."
    assert_tables 2, 3, 4
    assert_in_delta 0, page.evaluate_script(<<~JS), 2
      document.querySelector("[data-judge-table='4']").getBoundingClientRect().top
    JS
    pick "All 4"
    assert_selector "[data-judge-table='4'] [data-judge-nobody-here]"
    assert_selector "[data-judge-table='4'] [data-judge-open-call]"
    pick "No result 3"
    within("[data-judge-table='4']") { click_button "Undo" }
    assert_selector "[data-judge-table='4'] [data-judge-nobody]"
  end

  test "a result reported elsewhere takes the table out of the list by itself, with a menu open" do
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    pick "No result 3"
    find("[data-judge-table='2'] [data-judge-watch-menu] summary").click
    Results::Apply.call(pod: @pods[2], type: "Draw")
    3.times { perform_enqueued_jobs }

    assert_selector "[data-judge-views] button[aria-pressed=true]", text: "No result 2", wait: 8
    assert_tables 2, 4
    assert_selector "[data-judge-watch-menu][open]", count: 1
  end

  test "the seats of the tables side by side stay level, with and without a result" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 1440, height: 900,
                                                                          deviceScaleFactor: 1, mobile: false)
    refresh
    tops = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-judge-seats]")].slice(0, 2).map((list) => list.getBoundingClientRect().top)
    JS

    assert_in_delta(*tops, 0.5)
  end

  test "on the narrowest phone every table is named whole and every count is in sight" do
    use_phone_viewport(width: 360)
    @pods.each { |pod| pod.update!(number: pod.number + 124, extra_time: 13) }
    { "pt" => "Sem resultado 3", "en" => "No result 3", "es" => "Sin resultado 3" }.each do |locale, words|
      visit organizer_tournament_judge_calls_path(@event, locale: locale)
      assert_selector "[data-judge-views] button", text: words
      # As with three figures in each count.
      page.execute_script("document.querySelectorAll('[data-judge-views] span').forEach((el) => el.append('28'))")
      assert_empty page.evaluate_script(<<~JS), locale
        [...document.querySelectorAll("[data-judge-views] span, [data-judge-table-head] h3")]
          .filter((el) => el.scrollWidth > el.clientWidth).map((el) => el.textContent)
      JS
      assert_equal 360, page.evaluate_script(<<~JS), locale
        Math.max(360, ...[...document.querySelectorAll("[data-judge-tables] *")]
          .filter((el) => el.checkVisibility()).map((el) => el.getBoundingClientRect().right))
      JS
    end
  end

  test "before the round starts the tables without a result keep their usual foot" do
    @round.update!(started_at: nil)
    refresh
    pick "No result 3"

    assert_selector "[data-judge-table] [data-judge-open-call]", count: 3
  end

  private

  def pick(words) = find("[data-judge-views] button", text: words).click

  def assert_tables(*numbers)
    assert_selector "[data-judge-table]", count: numbers.size
    assert_equal(numbers.map(&:to_s), all("[data-judge-table]").pluck("data-judge-table"))
  end
end
