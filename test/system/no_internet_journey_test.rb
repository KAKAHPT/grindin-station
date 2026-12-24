# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/no_internet_page_steps"

# Emergency mode from one end to the other, as a venue lives it: from the round page to the emergency page, the line
# cut, the tournament played on, the browser closed on the way, and the site taking it back and finishing it.
class NoInternetJourneyTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- three whole days
  include NoInternetPageSteps

  # A browser with a folder of its own, one per test process: closed and started again it still has what it kept.
  FOLDER = Rails.root.join("tmp/no_internet_browser_#{Process.pid}")
  Minitest.after_run { FileUtils.rm_rf(FOLDER) }

  driven_by :selenium, using: :headless_chrome, screen_size: SCREEN,
                       options: { name: :browser_that_remembers } do |options|
    options.add_argument("--user-data-dir=#{FOLDER.join(Process.pid.to_s)}")
    options.add_preference("credentials_enable_service", false)
    options.add_preference("profile.password_manager_leak_detection", false)
    options.add_option("goog:loggingPrefs", { browser: "ALL" })
  end

  NAMES = ["Ângela Simões", "João Conceição", "Íris Gonçalves", "Iñaki Muñoz", "Søren Kjær", "Zoë Łukasz",
           "D'Artagnan Ção", "Chloé Lefèvre", "Björn Östlund", "Márcia Leitão", "Hélder Félix", "Tomás Brandão",
           "Inês Magalhães"].freeze

  # A table on the organizer's round page.
  SITE_TABLES = "[id^=pod_]:not([id$=_state])"

  setup do
    @event = running_event(players: NAMES.size, rounds: 2, cut: 4)
    @event.event_participants.order(:id).zip(NAMES) { |entry, name| entry.player.user.update!(name: name) }
    @round = @event.rounds.sole
    clear_enqueued_jobs
  end

  test "prepared on the round page, played to the final without internet, and finished on the site" do # rubocop:disable Metrics/BlockLength -- one day
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_round_path(@event, @round)
    click_link "Prepare"
    assert_text "This computer is ready.", wait: 60
    Results::Apply.call(pod: @round.pods.find_by!(number: 1), type: "Draw", winner: nil, by: nil)
    switch_to_window(window_opened_by { click_link "Back to the site" }) # the prepared tab stays
    assert_text "Ready for no internet"
    assert_eventually { copy_on_the_round_page["open"] == 3 }

    @line.cut
    click_link "Emergency mode"
    assert_text "Round 1. 1 of 4 tables have a result.", wait: 20
    assert_text "There is no internet."
    click_button "Go on without internet"
    assert_text "1 of 4 tables have a result", wait: 30
    play_round(1)
    drop("Íris Gonçalves", said: "The tables of Round 2 were made again.")
    show_round "Round 1"
    correct(2)
    within("dialog") { click_button "Change result" }
    assert_text "Table 2: draw. Saved."
    click_button "Go to Round 2"
    assert_text "Round 2 is ready."
    results = kept
    assert_eventually { place_kept["round"].nil? }

    close_the_browser
    visit "/no-internet/"
    assert_text "Round 2 is ready. Publish it, then tell the room.", wait: 30
    assert_equal results, kept
    publish_and_play(2)
    drop("Tomás Brandão", said: "Tomás Brandão was dropped.")
    show_round "Round 2"
    click_button "Make cut"
    assert_text "Finals is ready."
    publish_and_play(3, close: false)
    assert_text "Everything is played. When the internet is back"
    standings = standings_here
    here = rounds_here

    internet_back
    assert_text "Update the tournament online, then close this last round on the site."
    code = kept["log"]["end"]
    update_the_site
    assert_text(/Everything matches\. Ready to update the site\.\s+2 rounds, 7 tables, 2 drops\./)
    answer("Update now", state: "updating")
    assert_text "Done. On the site: Finals.", wait: 20
    assert_no_selector ".ni-strip"
    assert_equal code, fingerprint(@event)
    finish_on_the_site(here, standings)
  end

  test "changed on the site meanwhile: this computer is used, and the site has what was played here" do
    play_here_and_change_the_site
    here = seats_on_screen
    code = kept["log"]["end"]
    update_the_site
    assert_text "The site and this computer are not the same", wait: 20
    assert_selector "tr", text: "#{@dropped.name} Playing Dropped"
    answer("Use this computer", state: "writing")
    assert_text "Done. On the site: Round 2.", wait: 20

    assert_equal code, fingerprint(@event)
    assert_not @event.reload.no_internet_held
    assert_not @dropped.reload.dropped
    visit organizer_tournament_rounds_path(@event)
    assert_equal(here, tables_in(SITE_TABLES).map { |table, names, _| [table[/\d+/], names] })
    assert_button "Publish"
  end

  test "changed on the site meanwhile: the site is kept, and the file saved first still has what was played here" do
    play_here_and_change_the_site
    here = seats_on_screen
    site = fingerprint(@event)
    update_the_site
    click_button "Keep the site", wait: 20
    within("dialog") { click_button "Keep the site" }
    assert_text "The site's version stays.", wait: 20

    assert_equal site, fingerprint(@event)
    assert_not @event.reload.no_internet_held
    assert_nil kept
    visit "/no-internet/"
    attach_file "ni_file", downloaded, visible: :all
    assert_text "Round 2 is ready.", wait: 30
    assert_equal here, seats_on_screen
  end

  test "set from a phone while the computer has no internet: it is that computer's when it comes back" do # rubocop:disable Metrics/BlockLength -- two people
    prepare
    without_internet
    play_round(1)
    phone = open_new_window
    within_window(phone) do
      use_phone_viewport
      visit site_address(organizer_tournament_round_path(@event, @round))
      find("[data-hero-menu] summary").click
      accept_confirm { click_button "The internet went: tell the players" }
      assert_text "A computer is running this event without internet."
      assert_no_button "Close round"
    end
    hold = NoInternet::Hold.standing.sole
    assert_nil hold.laptop

    internet_back
    assert_eventually { hold.reload.laptop == kept["log"]["laptop"] }
    update_the_site
    answer("Update now", state: "updating")
    assert_text "Done. On the site: Round 2.", wait: 20
    assert_equal "updated", hold.reload.release_reason
    within_window(phone) do
      visit site_address(organizer_tournament_rounds_path(@event))
      assert_no_text "A computer is running this event without internet."
      assert_button "Publish"
    end
    phone.close
  end

  private

  # The phone has its own internet: past the line that is cut.
  def site_address(path) = "#{Capybara.current_session.server.base_url}#{path}"

  # Round 1 played and closed here; on the site somebody gave another result and dropped a player.
  def play_here_and_change_the_site # rubocop:disable Metrics/AbcSize
    prepare
    without_internet
    play_round(1)
    winner = @round.pods.find_by!(number: 1).seatings.find_by!(order: 2).event_participant
    Results::Apply.call(pod: @round.pods.find_by!(number: 1), type: "Win", winner: winner, by: nil)
    @dropped = @round.pods.find_by!(number: 4).event_participants.first
    Registrations::Drop.call(participant: @dropped, by: users(:organizer_user))
    internet_back
  end

  def copy_on_the_round_page
    page.evaluate_async_script(<<~JS, @event.id)
      const [event, done] = arguments
      const { noInternetLineStoreValue: address } = document.querySelector("[data-controller=no-internet-line]").dataset
      import(address).then(({ Store }) => Store.open()).then((store) => store.event(event).kept()).then(done)
    JS
  end

  # Where the person was, which the page writes down after showing it.
  def place_kept
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      import("no_internet/store").then(({ Store }) => Store.open()).then((store) => store.place()).then(done)
    JS
  end

  def drop(name, said:)
    click_button "Players"
    within("li[data-name='#{name}']") { click_button "Drop" }
    within("dialog") { click_button "Drop" }
    assert_text said
  end

  # The whole browser, not a tab: only what it wrote on the disk is there afterwards.
  def close_the_browser = page.driver.quit

  # { "Round 1" => [[table, [names], winner], …], … }
  def rounds_here
    ["Round 1", "Round 2", "Finals"].index_with do |name|
      show_round name
      assert_selector ".round-menu summary", text: name
      tables_in("[data-table]")
    end
  end

  def tables_in(selector)
    all(selector).map do |table|
      [table.find(".px-head").text[/Table \d+/], table.all("li").pluck("data-name"),
       table.all("li.px-win", wait: 0).pluck("data-name")]
    end
  end

  def standings_here
    click_button "Standings"
    all(".ni-table tbody tr").map { |row| row.all("th, td").first(3).map(&:text) }
  end

  def update_the_site
    click_button "Update the tournament online"
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id, state: "checking") }
    site_works
  end

  def answer(choice, state:)
    click_button choice
    within("dialog") { click_button choice } if state == "writing"
    assert_eventually { NoInternet::Update.order(:updated_at).last.state == state }
    site_works
  end

  # The same tables, seats, results and standings on the site's own pages; then its last round is closed there.
  def finish_on_the_site(here, standings) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    within_window(window_opened_by { click_link "Open the round on the site" }) do
      here.each do |name, tables|
        visit organizer_tournament_round_path(@event, @event.rounds.find_by!(number: here.keys.index(name) + 1))
        assert_equal tables, tables_in(SITE_TABLES), name
      end
      visit play_standings_path(@event.slug)
      assert_equal standings, standings_on_the_site
      visit organizer_tournament_rounds_path(@event)
      click_button "Close round"
      assert_text I18n.t("rounds.tournament_finished")
      perform_enqueued_jobs
      assert_predicate @event.reload, :finished?
      assert_equal here["Finals"].dig(0, 2), @event.event_participants.where(final_position: 1).map(&:name)
    end
    assert_text "The site has everything."
  end

  def standings_on_the_site
    all("[data-standings-card] tbody tr").map do |row|
      row.all("th, td").first(3).map { |cell| cell.text.lines.first.to_s.strip }
    end
  end
end
