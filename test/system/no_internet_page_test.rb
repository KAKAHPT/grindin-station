# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/no_internet_page_steps"

# The emergency page in a real browser: prepared while there is internet, then the line is cut for good (CutLine) and
# the tournament goes on, through reloads, closed tabs and files, until the site can take it back.
class NoInternetPageTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one page, one day
  # rubocop:disable Metrics/BlockLength -- each story reads from top to bottom
  include NoInternetPageSteps

  setup { @event = running_event(players: 16, rounds: 3, cut: 4) }

  test "two rounds without internet, a reload and a closed browser tab in between, and the site takes it all" do
    prepare
    without_internet
    assert_text "WITHOUT INTERNET"
    assert_no_errors "going on without internet"
    play_round(1)
    assert_text "Round 2 is ready. Publish it, then tell the room."
    assert_text "Round over: save a copy to a USB stick"
    click_button "Publish"
    assert_text "Round 2 is out. Start the clock when everybody is seated."
    click_button "Start"
    assert_text "0 of 4 tables have a result"
    win(1)
    before = seats_on_screen

    reload
    assert_text "1 of 4 tables have a result", wait: 30
    assert_equal before, seats_on_screen
    window = open_new_window
    page.driver.browser.close
    page.driver.browser.switch_to.window(window.handle)
    visit "/no-internet/" # with no event in the address: the one left open last
    assert_text "1 of 4 tables have a result", wait: 30
    assert_equal before, seats_on_screen
    play_round(2)
    assert_text "Round 3 is ready."

    assert_site_takes(kept, rounds: 3)
    assert_no_errors "the whole afternoon"
  end

  test "drops, corrections, an undone round, the cut, and the last round left for the site" do
    prepare
    without_internet
    play_round(1)
    name = first("[data-table='1'] li")["data-name"]
    click_button "Players"
    within("li[data-name='#{name}']") { click_button "Drop" }
    within("dialog") { assert_text "its tables will be made again" and click_button "Drop" }
    assert_text "#{name} was dropped. The tables of Round 2 were made again."
    assert_no_selector "dialog"
    within("li[data-name='#{name}']") { click_button "Undo drop" }
    within("dialog") { click_button "Undo drop" }
    assert_text "#{name} is back in the tournament."

    show_round "Round 1"
    assert_text "Round 1 is closed"
    correct(2)
    within("dialog") { assert_text "The tables of Round 2 stay as they are." and click_button "Change result" }
    assert_text "Saved."
    click_button "Go to Round 2"
    click_button "Undo round"
    within("dialog") { click_button "Undo round" }
    assert_text "Round 2 was undone."
    click_button "Close round"
    assert_text "Round 2 is ready."
    2.upto(3) { |number| publish_and_play(number) }
    assert_text "The Swiss rounds are over. Make the cut."
    click_button "Make cut"
    assert_text "Finals is ready."
    click_button "Publish"
    click_button "Start"
    assert_text "Press the name of the winner"
    play_round(4, close: false)
    assert_text "Everything is played."
    assert_no_button "Close round"
    assert_site_takes(kept, rounds: 4)
  end

  test "what cannot be done says why and leaves nothing behind" do
    prepare
    without_internet
    win(2)
    click_button "Close round"
    assert_text "Tables 1, 3, 4 have no result yet."
    assert_equal 1, kept["log"]["actions"].size

    page.execute_script(<<~JS)
      window.add = IDBObjectStore.prototype.add
      IDBObjectStore.prototype.add = () => { throw new DOMException("", "QuotaExceededError") }
    JS
    pick(1)
    assert_text "This computer's disk is full."
    assert_text "1 of 4 tables have a result"
    page.execute_script("IDBObjectStore.prototype.add = window.add")
    assert_equal 1, kept["log"]["actions"].size
    win(1)
    assert_text "2 of 4 tables have a result"
    assert_equal "change_1_1", page.evaluate_script("document.activeElement.dataset.key") # the keyboard stays there
    assert_equal [1, 2], kept["log"]["actions"].pluck("n")
  end

  test "a winner pressed while another table is being saved is not lost, and Escape closes the big clock" do
    prepare
    without_internet
    within("[data-table='1']") { first("li button").click }
    page.execute_script(<<~JS)
      document.querySelector("[data-key=ok_1_1]").click()
      document.querySelector("[data-table='2'] li button").click()
    JS
    assert_text(/Table 1: .+ wins\. Saved\./)
    within("[data-table='2']") do
      assert_selector "li[data-selected]"
      click_button "Confirm:"
    end
    assert_text(/Table 2: .+ wins\. Saved\./)
    find("[data-clock]").click
    assert_selector "[data-clock].fixed"
    page.execute_script("document.activeElement.blur()") # Safari gives a pressed button no keyboard
    page.driver.browser.action.send_keys(:escape).perform
    assert_no_selector "[data-clock].fixed"
  end

  test "a second tab says the page is open already, and may take over" do
    prepare
    without_internet
    first = current_window
    second = open_new_window
    within_window(second) do
      visit page_address
      assert_text "Emergency mode is open in another tab."
      click_button "Go on here"
      assert_text "0 of 4 tables have a result", wait: 30
      win(1)
    end
    within_window(first) do
      assert_text "Emergency mode is open in another tab."
      assert_no_selector "[data-table]"
      click_button "Go on here"
      assert_text "1 of 4 tables have a result", wait: 30
    end
    second.close
  end

  test "a saved copy goes on in another browser; a damaged one, or another file, is refused" do
    prepare
    without_internet
    play_round(1)
    click_button "Save a copy"
    assert_text(/Last file: \d\d:\d\d, in Downloads/)
    assert_text(/grindin-torneio-\h+-round-2-\d{4}\.json is in this computer's downloads\. Now copy it to a USB stick/)
    file = downloaded
    assert_match(/\Agrindin-torneio-\h+-round-2-\d{4}\.json\z/, file.basename.to_s)
    expected = [kept, seats_on_screen]

    damaged = @downloads.join("damaged.json").tap { |path| path.write(file.read.sub("Win", "Draw")) }
    other = @downloads.join("other.json").tap { |path| path.write("{}") }
    forget_event
    visit "/no-internet/"
    reload
    assert_text "If you have a saved copy of a tournament, open it here."
    attach_file "ni_file", damaged, visible: :all
    assert_text "This file is damaged."
    click_button "Back"
    attach_file "ni_file", other, visible: :all
    assert_text "This file is not a copy of a tournament."
    click_button "Back"
    attach_file "ni_file", file, visible: :all
    assert_text "Round 2 is ready.", wait: 30
    assert_equal expected, [kept, seats_on_screen]

    # The same file again over what goes on here: a question first, and a no changes nothing.
    click_button "Publish"
    assert_text "Round 2 is out. Start the clock when everybody is seated."
    visit "/no-internet/##{SecureRandom.uuid}"
    assert_text "This computer was not prepared, and there is no internet.", wait: 20
    attach_file "ni_file", file, visible: :all
    assert_text "This computer already has this tournament", wait: 30
    within("dialog") { click_button "Cancel" }
    assert_text "This computer was not prepared, and there is no internet.", wait: 20
    assert_equal expected.first["log"]["actions"].size + 1, kept["log"]["actions"].size
  end

  test "tables, names and slips on paper" do
    prepare
    without_internet
    page.execute_script("window.print = () => { window.printed = document.getElementById('ni_paper').textContent }")
    click_button "Print", exact: true
    ["Tables", "Names, A to Z", "Result slips"].each do |sheet|
      click_button sheet
      find("[data-key=print]").click
      printed = page.evaluate_script("window.printed")
      @event.event_participants.each { |player| assert_includes printed, player.name }
      assert_includes printed, "Table 4"
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", media: "print")
      assert_no_selector "#ni_strip, .ni-top, #ni_main"
      assert_selector "#ni_paper", text: "Table 4"
      page.driver.browser.execute_cdp("Emulation.setEmulatedMedia", media: "")
    end
  end

  test "the copy says from when it is and what it had" do
    prepare
    @event.rounds.first.pods.order(:number).first(2).each do |pod|
      Results::Apply.call(pod: pod, type: "Draw", winner: nil, by: nil)
    end
    @line.cut
    reload
    assert_text "Round 1. 0 of 4 tables have a result.", wait: 20
    assert_text(/Copy from \d\d:\d\d\. Results given on the site after that are not here/)
    assert_text "Players with mobile data can still give results on the site."
    assert_no_text "The internet is working."

    @line.join
    reload
    assert_text "Round 1. 2 of 4 tables have a result.", wait: 20
    assert_text "The internet is working."
  end

  test "a computer that was never prepared says so" do
    sign_in_as(users(:organizer_user))
    visit page_address
    assert_button "Prepare"
    @line.cut
    page.execute_script("dispatchEvent(new Event('offline'))")
    assert_text "This computer was not prepared, and there is no internet."
  end

  test "signed out, it asks to sign in and comes back to the same event" do
    visit page_address
    assert_text "Sign in to prepare this computer."
    click_link "Sign in"
    fill_in "session_email_address", with: users(:organizer_user).email_address
    fill_in "session_password", with: "password123"
    click_button "Sign in"
    assert_button "Prepare", wait: 20
  end

  test "coming from the round page it prepares by itself, and the way back leads there" do
    sign_in_as(users(:organizer_user))
    round = organizer_tournament_round_path(@event, @event.rounds.first)
    visit round
    page.execute_script("location.href = '#{page_address}'")
    assert_text "This computer is ready.", wait: 40
    assert_text "If you can, prepare a second computer too"
    assert_link "Back to the site", href: round
    assert_text %r{127\.0\.0\.1:\d+/no-internet$}
  end

  test "the internet back: the strip turns green and the site knows who runs the event" do
    prepare
    without_internet
    win(1)
    @line.join
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_text "The internet is back.", wait: 20
    assert_button "Update the tournament online"
    assert_eventually { @event.reload.no_internet_held }
    laptop = kept["log"]["laptop"]
    assert_equal laptop, NoInternet::Hold.standing.find_by(event: @event).laptop

    NoInternet::Hold.take_back(@event, by: users(:organizer_user))
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_text "An organizer took the event back on the site.", wait: 20
    assert_not @event.reload.no_internet_held
  end

  test "the tournament goes back to the site, leaves this computer, and may go on here when the internet goes again" do
    prepare
    without_internet
    play_round(1)
    @line.join
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_eventually { @event.reload.no_internet_held }
    click_button "Update the tournament online", wait: 20
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id) }
    site_works
    find("#ni_main .btn-primary", wait: 20).click
    assert_eventually { NoInternet::Update.last.state == "updating" }
    site_works
    assert_text "Done. On the site: Round 2", wait: 20
    assert_text "This computer is still ready, in case the internet goes again."
    page.execute_script("dispatchEvent(new Event('online'))")
    sleep 1
    assert_not @event.reload.no_internet_held, "this computer took the event again"
    assert_equal [2, true], [@event.rounds.count, @event.rounds.find_by(number: 1).past?]

    first("#ni_main .btn-primary").click
    page.driver.browser.switch_to.window(page.driver.browser.window_handles.first)
    assert_text "This computer is ready."
    assert_nil kept
    assert_no_selector ".ni-strip"

    @line.cut
    click_button "Go on without internet"
    assert_text "Round 2 is ready.", wait: 30
    publish_and_play(2)
    assert_site_takes(kept, rounds: 3)
  end

  test "the internet goes again as soon as the site has it: the computer says it is not ready any more" do
    prepare
    without_internet
    play_round(1)
    internet_back
    click_button "Update the tournament online"
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id) }
    site_works
    page.execute_script(<<~JS)
      const asking = window.fetch
      window.fetch = (address, ...rest) => address.endsWith?.("/copy") ? Promise.reject(new TypeError("gone")) : asking(address, ...rest)
    JS
    click_button "Update now", wait: 20
    assert_eventually { NoInternet::Update.last.state == "updating" }
    site_works
    assert_text "This computer is no longer prepared.", wait: 20
    first("#ni_main .btn-primary").click
    page.driver.browser.switch_to.window(page.driver.browser.window_handles.first)
    assert_text "The site has everything."
    assert_text "The tournament was removed from this computer."
  end

  test "another version of the page is offered, and takes the place of the one kept" do
    prepare
    visit "/?locale=pt"
    visit page_address
    assert_text "The site has a newer version of this page.", wait: 20
    click_button "Prepare again"
    assert_button "Continuar sem internet", wait: 60
    assert_text "Este computador está pronto."
    @line.cut
    reload
    assert_text "Ronda 1. 0 de 4 mesas têm resultado.", wait: 20
  end

  test "an event another computer has is not started without saying so" do
    prepare
    NoInternet::Hold.take(@event, by: users(:organizer_user), laptop: SecureRandom.uuid)
    reload
    assert_text "Another computer is running this event.", wait: 20
  end

  test "module off: whoever has the page stored reads so, and cannot start" do
    prepare
    Features.settings = Features.launch
    reload
    assert_text "Emergency mode is switched off on the site.", wait: 20
    assert_no_button "Go on without internet"
  end

  # rubocop:enable Metrics/BlockLength

  test "a winner cannot be confirmed while something else is being written: the press would go nowhere" do
    prepare
    without_internet
    play_round(1, close: false)
    within("[data-table='1']") do
      click_button "Change result"
      click_button "Draw"
      assert_button "Confirm: draw"
    end
    grey = page.evaluate_script(<<~JS)
      (() => {
        document.querySelector("[data-key=step]").click()
        return document.querySelector("[data-key^=ok_]").disabled
      })()
    JS

    assert grey, "while the round is being closed"
    assert_text "Round 2 is ready"
  end

  private

  def forget_event
    page.evaluate_async_script(<<~JS, @event.id)
      const [id, done] = arguments
      import("no_internet/store").then(async ({ Store }) => {
        const store = await Store.open()
        await store.event(id).remove()
        await store.remember(null)
      }).then(done)
    JS
  end

  # Past the browser's own page: the site reads what the page kept, plays it with its own services and stands the same.
  def assert_site_takes(body, rounds:) # rubocop:disable Metrics/AbcSize
    log = NoInternet::Log.new(body["log"], event_id: @event.id)
    played = NoInternet::Played.new(body["played"], code: log.end)
    update = NoInternet::Update.receive(@event, log: log, played: played, by: users(:organizer_user))
    assert_update_is "ready", update
    update.apply!(by: users(:organizer_user))
    assert_update_is "done", update
    assert_equal log.end, fingerprint(@event)
    assert_equal rounds, @event.rounds.count
  end

  def assert_update_is(state, update)
    site_works
    assert_equal state, update.reload.state, update.report.inspect
  end
end
