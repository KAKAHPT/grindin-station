# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/no_internet_page_steps"
require_relative "../support/push_devices"

# Around the emergency page: what a computer keeps and for how long, how the page is renewed or taken away, the ways out
# of it, and the moments when what is on the screen could be taken for something else.
class NoInternetCareTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  # rubocop:disable Metrics/BlockLength -- each story reads from top to bottom
  include NoInternetPageSteps
  include PushDevices

  LINE = "[data-controller=no-internet-line]"

  setup do
    @event = running_event(players: 16, rounds: 3, cut: 4)
    ENV["VAPID_PRIVATE_KEY"] = VAPID # the site's phone notices have a worker of their own (/service-worker.js)
  end

  teardown { ENV.delete("VAPID_PRIVATE_KEY") }

  test "opened by mistake with the internet working: leaving gives the event back to everybody" do
    prepare
    click_button "Go on without internet"
    within("dialog") do
      assert_text "Players can no longer give results on their phones"
      click_button "Cancel"
    end
    assert_text "This computer is ready."
    assert_equal 0, NoInternet::Hold.count
    go_on_with_internet
    assert_eventually { @event.reload.no_internet_held }
    click_button "Leave emergency mode"
    assert_button "Go on without internet"
    assert_not @event.reload.no_internet_held
    assert_equal "left", NoInternet::Hold.sole.release_reason

    # Without the site nothing is left behind its back.
    go_on_with_internet
    assert_eventually { @event.reload.no_internet_held }
    @line.cut
    click_button "Leave emergency mode"
    assert_text "The site has to hear that this computer gives the event back", wait: 20
    assert_button "Leave emergency mode"
    assert @event.reload.no_internet_held
  end

  test "the browser's Back goes from Players and the big clock to the round, and the clock says how to close it" do
    prepare
    without_internet
    win(1)
    click_button "Players"
    assert_text "16 players in the tournament"
    page.go_back
    assert_text "1 of 4 tables have a result"
    find("[data-clock]").click
    assert_selector "[data-clock].fixed", text: "Back to the round"
    page.go_back
    assert_no_selector "[data-clock].fixed"
    find("[data-clock]").click
    find("[data-clock].fixed").click
    assert_no_selector "[data-clock].fixed"
    assert_text "1 of 4 tables have a result"
    assert_selector "[data-clock] .sr-only", text: "Round clock", visible: :all
  end

  test "time up: the round's clock says Overtime and counts up, filling the screen too" do
    prepare
    without_internet
    page.execute_script(<<~JS)
      const clock = document.querySelector("[data-clock]")
      clock.dataset.clock = Date.now() - (Number(clock.dataset.seconds) + 130) * 1000
    JS
    assert_selector "[data-clock] [data-time] .clk-over", text: /\AOvertime 02:1\d\z/
  end

  test "the next step is on every screen, with the way back to the round" do
    prepare
    without_internet
    play_round(1)
    click_button "Print", exact: true
    click_button "Back to Round 2"
    assert_text "Round 2 is ready."
    click_button "Print", exact: true
    click_button "Publish"
    assert_text "Round 2 is out."
    click_button "Standings"
    click_button "Start"
    assert_text "0 of 4 tables have a result"
    click_button "Players"
    click_button "Close round"
    assert_text "Tables 1, 2, 3, 4 have no result yet."
    assert_selector "[data-table]", count: 4
  end

  test "a double click on Publish does not start the clock" do
    prepare
    without_internet
    play_round(1)
    find_button("Publish").double_click
    assert_text "Round 2 is out."
    sleep 0.5
    assert_equal %w[close publish], kept["log"]["actions"].pluck("do").last(2)
  end

  test "far down a long page the count and the next step are at the foot of the window" do
    prepare
    without_internet
    page.current_window.resize_to(500, 700)
    assert_no_selector ".ni-low"
    (1..4).each { |table| win(table) }
    page.execute_script("scrollTo(0, document.body.scrollHeight)")
    within(".ni-low") do
      assert_text(/Table 4: .+ wins\. Saved\./)
      click_button "Close round"
    end
    assert_text "Round 2 is ready."
  ensure
    page.current_window.resize_to(*ApplicationSystemTestCase::SCREEN)
  end

  test "the site has it already and the tab never heard: said so, and removed, whatever was played there since" do
    prepare
    without_internet
    play_round(1)
    body = kept
    internet_back
    bring(body)
    second = @event.rounds.find_by!(number: 2)
    second.update_columns(published: true, started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    Results::Apply.call(pod: second.pods.first, type: "Draw", winner: nil, by: nil)
    code = fingerprint(@event)

    reload
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id, state: "checking") }
    site_works
    assert_text "The site already has everything played here, and has moved on.", wait: 20
    assert_no_button "Use this computer"
    assert_no_selector ".ni-strip"
    assert_text "This computer is still ready, in case the internet goes again."
    assert_nil kept
    assert_equal code, fingerprint(@event)
    assert_not @event.reload.no_internet_held
  end

  test "each thing done has the site's hour, whatever this computer's clock is put to afterwards" do
    prepare
    without_internet
    change(clock: 3.hours.in_milliseconds) # it was three hours slow when the copy was made
    play_round(1)
    click_button "Publish"
    click_button "Start"
    begun = find("[data-clock]")["data-clock"].to_i
    assert_in_delta page.evaluate_script("Date.now()"), begun, 60_000
    change(clock: 0)
    log = kept["log"]

    assert_equal 0, log["clock"]
    log["actions"].each { |action| assert_in_delta 3.hours.from_now, Time.iso8601(action["at"]), 120 }
  end

  test "a file opened on another computer says from when it is, and its first result tells the site who has it" do
    prepare
    without_internet
    win(1)
    click_button "Save a copy"
    file = downloaded
    forget_all
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const request = indexedDB.open("no_internet")
      request.onsuccess = () => {
        const change = request.result.transaction("settings", "readwrite")
        change.objectStore("settings").delete("laptop")
        change.oncomplete = () => { request.result.close(); done() }
      }
    JS
    @line.join
    visit "/no-internet/"
    reload
    attach_file "ni_file", file, visible: :all
    assert_text(/Copy saved: \d\d:\d\d\. What was done after that is not here: enter it again\./, wait: 30)
    assert_text "The internet is back.", wait: 20
    sleep 1
    assert_equal 0, NoInternet::Hold.count, "opened, and nothing more"
    win(2)
    assert_eventually { NoInternet::Hold.standing.exists?(event: @event) }
    assert_equal kept["log"]["laptop"], NoInternet::Hold.standing.sole.laptop
  end

  test "a file opened by somebody signed out: sign in and open it again" do
    prepare
    without_internet
    click_button "Save a copy"
    file = downloaded
    @line.join
    forget_all
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      caches.keys().then((all) => Promise.all(all.map((one) => caches.delete(one)))).then(() => done())
    JS
    page.driver.browser.manage.delete_all_cookies
    visit "/no-internet/"
    reload
    attach_file "ni_file", file, visible: :all
    assert_text "Sign in and open the saved copy again.", wait: 30
    assert_selector "a.btn-primary", text: "Sign in"
    assert_selector "button.btn-secondary", text: "Back"
  end

  test "the line cut on the update screen: the strip says so at once" do
    prepare
    without_internet
    win(1)
    internet_back
    click_button "Update the tournament online"
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id) }
    site_works
    assert_button "Update now", wait: 20
    @line.cut
    click_button "Update now"
    assert_text "No connection to the site", wait: 20
    assert_text "WITHOUT INTERNET", wait: 5
    @line.join
    click_button "Try now"
    assert_text "The internet is back.", wait: 20
  end

  test "a computer left open does not take a tournament that another one brought back" do
    prepare
    without_internet
    win(1)
    NoInternet::Hold.take(@event, by: users(:organizer_user), laptop: SecureRandom.uuid)
    @event.with_lock { NoInternet::Hold.release(@event, reason: "updated") }
    internet_back
    assert_text "This tournament came back to the site from another computer."
    assert_no_selector ".ni-strip-back"
    assert_not @event.reload.no_internet_held
    assert_selector "button.btn-secondary", text: "Update the tournament online"
  end

  test "taken back by an organizer: amber, and a question before anything is sent" do
    prepare
    without_internet
    win(1)
    internet_back
    assert_eventually { NoInternet::Hold.standing.exists?(event: @event) && place_of_hold == 1 }
    NoInternet::Hold.take_back(@event, by: users(:organizer_user))
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_text "An organizer took the event back on the site.", wait: 20
    assert_no_selector ".ni-strip-back"
    click_button "Update the tournament online"
    within("dialog") { assert_text "Have you agreed this with the organizer?" and click_button "Cancel" }
    assert_no_selector "dialog"
    assert_equal 0, NoInternet::Update.count
    click_button "Update the tournament online"
    within("dialog") { click_button "Yes, go on" }
    assert_eventually { NoInternet::Update.count == 1 }
  end

  test "switched off on the site while it was played here: the account is not blamed, and it goes on later" do
    prepare
    without_internet
    win(1)
    Features.settings = Features.settings.merge(no_internet: false)
    internet_back
    assert_text "Emergency mode is switched off on the site. Nothing is lost"
    click_button "Update the tournament online"
    assert_selector "h1", text: "Emergency mode is switched off on the site"
    assert_no_text "This account cannot"
    assert_equal 1, kept["log"]["actions"].size
    Features.settings = nil
    click_button "Check again"
    assert_eventually { NoInternet::Update.count == 1 }
  end

  test "the newest copy does not open: nothing starts from the older one without a word" do
    prepare
    play_on_the_site
    page.evaluate_async_script(<<~JS, @event.id)
      const [id, done] = arguments
      const work = async () => {
        const { Store } = await import("no_internet/store")
        const answer = await (await fetch(`/no-internet/events/${id}/copy`, { headers: { Accept: "application/json" } })).json()
        answer.copy.fingerprint = "0".repeat(64)
        await (await Store.open()).event(id).refresh(answer)
      }
      work().then(done)
    JS
    @line.cut
    reload
    assert_text "Round 2. 0 of 4 tables have a result.", wait: 20
    click_button "Go on without internet"
    within("dialog", wait: 30) { assert_text "from an older one: Round 1" and click_button "Cancel" }
    assert_button "Go on without internet"
    assert_nil kept
    click_button "Go on without internet"
    within("dialog", wait: 30) { click_button "Go on from the older copy" }
    assert_text "0 of 4 tables have a result", wait: 30
    assert_selector ".round-menu summary", text: "Round 1"
  end

  test "a copy written in a way this computer cannot read does not take the place of one it can" do
    prepare
    before = facts
    page.evaluate_async_script(<<~JS, @event.id)
      const [id, done] = arguments
      const work = async () => {
        const { Store } = await import("no_internet/store")
        const answer = await (await fetch(`/no-internet/events/${id}/copy`, { headers: { Accept: "application/json" } })).json()
        answer.copy.version += 1
        answer.engine = "newer"
        await (await Store.open()).event(id).refresh(answer)
      }
      work().then(done)
    JS

    assert_equal [before["taken_at"], "newer"], facts.values_at("taken_at", "site_engine")
  end

  test "Ruby breaks right after a result, or the browser closes its database: the result is kept whole" do
    prepare
    @line.cut
    page.execute_script(<<~JS)
      const { transaction } = IDBDatabase.prototype
      IDBDatabase.prototype.transaction = function (...asked) { window.database = this; return transaction.apply(this, asked) }
    JS
    click_button "Go on without internet"
    assert_selector "[data-table]", count: 4, wait: 30
    page.execute_script(<<~JS)
      const { stringify } = JSON
      let broken = false
      JSON.stringify = (value, ...rest) => {
        if (!broken && value?.data === true) { broken = true; throw new WebAssembly.RuntimeError("unreachable") }
        return stringify(value, ...rest)
      }
    JS
    win(1)
    body = kept
    assert_nothing_raised { NoInternet::Played.new(body["played"], code: body["log"]["end"]) }
    page.execute_script("window.database.close()")
    win(2)
    assert_equal [1, 2], kept["log"]["actions"].pluck("n")
  end

  test "a file from other rules can be sent from here, though not gone on with" do
    prepare
    without_internet
    play_round(1)
    click_button "Save a copy"
    file = other_rules(downloaded)
    @line.join
    page.execute_script("dispatchEvent(new Event('online'))")
    assert_button "Update the tournament online", wait: 20
    forget_all
    visit "/no-internet/"
    reload
    attach_file "ni_file", file, visible: :all
    assert_text "This copy can go to the site, but not go on in this computer.", wait: 30
    click_button "Update the tournament online", wait: 20
    assert_eventually { NoInternet::Update.exists?(event_id: @event.id, state: "checking") }
    site_works
    assert_text "The site would make other tables", wait: 20
    assert_button "Use this computer"
    click_button "Back to the round"
    assert_text "This copy can go to the site, but not go on in this computer."
  end

  test "new rules on the site: Prepare prepares, unless something is still run here, and then it says what" do
    leftover = @event
    prepare
    without_internet
    win(1)
    @line.join
    @event = running_event(players: 8)
    visit page_address
    click_button "Prepare"
    assert_text "This computer is ready.", wait: 60
    new_page_on_the_site do
      line_says "The site was updated. Prepare this computer again."
      click_link "Prepare"
      assert_text "“#{leftover.name}” is still open in emergency mode on this computer.", wait: 20
      click_button "Save a copy and remove it"
      within("dialog") { click_button "Save a copy and remove" }
      assert_text "This computer is ready.", wait: 60
      assert_match(/-round-1-/, downloaded.basename.to_s)
      line_says "Ready for no internet"
    end
  end

  test "signing out, a tournament that is over, an old copy or the person: the names do not stay on the computer" do
    prepare
    window = window_opened_by { click_link "Back to the site" }
    within_window(window) do
      visit root_path
      sign_out
      assert_text "You have been signed out."
      assert_eventually { stored_events.empty? }
    end
    window.close

    prepare
    @event.update_columns(state: Tournament.states[:finished]) # rubocop:disable Rails/SkipsModelValidations
    reload
    assert_text "This tournament has not started, or is already over.", wait: 20
    assert_eventually { stored_events.empty? }
    @event.update_columns(state: Tournament.states[:swiss]) # rubocop:disable Rails/SkipsModelValidations

    prepare
    click_button "Remove from this computer"
    within("dialog") { click_button "Remove" }
    assert_text "Open it from a tournament's round page."
    assert_empty stored_events

    prepare
    page.execute_script("const now = Date.now; Date.now = () => now() - 6 * 86400000")
    page.evaluate_async_script(<<~JS, @event.id)
      const [id, done] = arguments
      import("no_internet/store").then(async ({ Store }) => (await Store.open()).event(id).change({})).then(done)
    JS
    reload
    assert_text "Prepare this computer"
    assert_empty stored_events
  end

  test "a tournament being run here stays when the person signs out" do
    prepare
    without_internet
    win(1)
    @line.join
    visit root_path
    sign_out
    assert_text "You have been signed out."
    sleep 1
    assert_equal [true], stored_events.pluck("running")
    visit "/no-internet/"
    assert_text "1 of 4 tables have a result", wait: 30
  end

  test "module off: the page leaves the computers that kept it, but not under a tournament being played" do
    prepare
    without_internet
    win(1)
    Features.settings = Features.settings.merge(no_internet: false)
    @line.join
    ask_for_the_worker_again
    reload
    assert_text "1 of 4 tables have a result", wait: 30
    assert_not_empty shelves
    forget_all
    ask_for_the_worker_again
    reload
    assert_no_selector "#ni_main"
    assert_eventually { shelves.empty? }
    script = "navigator.serviceWorker.getRegistrations().then((all) => arguments[0](all.length))"
    assert_eventually { page.evaluate_async_script(script).zero? }
  end

  test "a page kept here that does not start is replaced by the site's, which then takes its place" do
    prepare
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const work = async () => {
        const name = (await caches.keys()).find((one) => one.startsWith("no-internet-"))
        const now = await caches.open(name)
        const old = await caches.open("no-internet-old")
        for (const file of await now.keys()) await old.put(file, await now.match(file))
        const { files } = JSON.parse(document.getElementById("ni_page").textContent)
        const main = files.find((file) => file.includes("no_internet/main"))
        const broken = main.replace("main-", "main-0")
        const html = (await (await old.match("/no-internet/")).text()).replaceAll(main, broken)
        await old.put("/no-internet/", new Response(html, { headers: { "Content-Type": "text/html" } }))
        await old.put(broken, new Response("throw new Error('a bad release')", { headers: { "Content-Type": "text/javascript" } }))
        await (await caches.open("no-internet")).put("/no-internet/current", new Response("old"))
        await caches.delete(name)
      }
      work().then(done)
    JS
    reload
    assert_text "This page has not started. Reload it.", wait: 15
    assert_includes page.driver.browser.logs.get(:browser).map(&:message).join, "a bad release"
    reload
    assert_text "This computer is ready.", wait: 60
    assert_not_includes shelves, "no-internet-old"
    @line.cut
    reload
    assert_text "Round 1. 0 of 4 tables have a result.", wait: 20
  end

  # The site's phone notices have a worker for the whole site: it is not this page's.
  test "the browser put only the worker away: opened once with internet, the page opens without it again" do
    prepare
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const work = async () => {
        const { serviceWorker } = navigator
        const ours = await serviceWorker.getRegistration("/no-internet/")
        const notices = await serviceWorker.register("/service-worker.js")
        while (!notices.active) await new Promise((next) => setTimeout(next, 50))
        await ours.unregister()
      }
      work().then(done)
    JS
    reload
    assert_text "Round 1. 0 of 4 tables have a result."
    script = <<~JS
      navigator.serviceWorker.getRegistrations().then((all) => arguments[0](all.find((one) => one.scope.endsWith("/no-internet"))?.active?.state))
    JS
    assert_eventually { page.evaluate_async_script(script) == "activated" }
    @line.cut
    reload
    assert_text "There is no internet.", wait: 20
  end

  test "with the worker of the phone notices there, a page whose own could not be put in place is not called ready" do
    sign_in_as(users(:organizer_user))
    visit page_address
    assert_button "Prepare"
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const { serviceWorker } = navigator
      const register = serviceWorker.register.bind(serviceWorker)
      serviceWorker.register = async (address, ...rest) => {
        if (address === "/no-internet/worker.js") throw new TypeError("503")
        return register(address, ...rest)
      }
      register("/service-worker.js").then(() => done())
    JS
    click_button "Prepare"
    assert_text "This browser does not let the page work without internet.", wait: 30
  ensure
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      navigator.serviceWorker.getRegistrations().then((all) => Promise.all(all.map((one) => one.unregister()))).then(() => done())
    JS
  end

  test "the address without its last bar opens without internet too" do
    prepare
    @line.cut
    visit "/no-internet"
    assert_text "Round 1. 0 of 4 tables have a result.", wait: 20
  end

  test "without internet there is no way to the site, and the internet can be tried again" do
    prepare
    @line.cut
    reload
    assert_text "There is no internet.", wait: 20
    assert_no_link "Back to the site"
    @line.join
    click_button "Try the internet again"
    assert_text "The internet is working."
    assert_link "Back to the site"
  end

  test "Back from the emergency page to the round page of before: nothing on it can be pressed" do
    prepare
    visit organizer_tournament_round_path(@event, @event.rounds.first)
    assert_selector LINE, text: "Ready for no internet"
    @line.cut
    click_link "Emergency mode"
    click_button "Go on without internet", wait: 20
    assert_selector "[data-table]", count: 4, wait: 30
    8.times do
      page.go_back
      break if page.has_selector?(LINE, wait: 2)
    end
    assert_selector LINE, text: "This page is from before: nothing can be pressed here.", wait: 20
    assert_nothing_to_press
  end

  test "a round page left open while the event goes on elsewhere here says so, and cannot be pressed" do
    prepare
    visit organizer_tournament_round_path(@event, @event.rounds.first)
    assert_selector LINE, text: "Ready for no internet"
    round = current_window
    emergency = open_new_window
    @line.cut
    within_window(emergency) do
      visit page_address
      click_button "Go on without internet", wait: 20
      assert_selector "[data-table]", count: 4, wait: 30
    end
    within_window(round) do
      page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")
      assert_selector LINE, text: "This page is from before: nothing can be pressed here.", wait: 20
      assert_nothing_to_press
      assert_selector "#{LINE} a.btn-primary", text: "Emergency mode"
      # With the internet back it is the site's own page again, which knows.
      @line.join
      page.execute_script("document.dispatchEvent(new Event('visibilitychange'))")
      assert_no_text "This page is from before", wait: 20
      assert_not page.evaluate_script("document.querySelector('.ob-acts').inert")
    end
    emergency.close
  end

  # rubocop:enable Metrics/BlockLength

  private

  def go_on_with_internet
    click_button "Go on without internet"
    within("dialog") { click_button "Go on without internet" }
  end

  def change(**facts)
    page.evaluate_async_script(<<~JS, @event.id, facts)
      const [id, facts, done] = arguments
      import("no_internet/store").then(async ({ Store }) => (await Store.open()).event(id).change(facts)).then(done)
    JS
  end

  def facts
    page.evaluate_async_script(<<~JS, @event.id)
      const [id, done] = arguments
      import("no_internet/store").then(async ({ Store }) => (await Store.open()).event(id).kept()).then(done)
    JS
  end

  def assert_nothing_to_press
    parts = "[...document.querySelectorAll('.ob-acts, [data-round-staff]')]"
    assert page.evaluate_script("#{parts}.length > 1 && #{parts}.every((part) => part.inert)")
  end

  def place_of_hold = facts.dig("hold", "number")

  # Read past the page's own scripts, which another page of the site does not have.
  def stored_events
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const request = indexedDB.open("no_internet")
      request.onsuccess = () => {
        const all = request.result.transaction("events").objectStore("events").getAll()
        all.onsuccess = () => { request.result.close(); done(all.result) }
      }
    JS
  end

  def shelves = page.evaluate_async_script("caches.keys().then(arguments[0])")

  def forget_all
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const work = async () => {
        const store = await (await import("no_internet/store")).Store.open()
        for (const event of await store.events()) await store.event(event.id).remove()
        await store.remember(null)
      }
      work().then(done)
    JS
  end

  # The browser does it by itself a moment after the page is opened. Until the new one is at work, or none is there.
  def ask_for_the_worker_again
    page.execute_script(<<~JS)
      window.asked = navigator.serviceWorker.getRegistration("/no-internet/").then(async (one) => { await one.update(); window.one = one })
    JS
    at_work = "window.one && !one.installing && !one.waiting && one.active?.state !== 'activating'"
    assert_eventually { page.evaluate_script(at_work) }
  end

  # The computer's own update came in while nobody was looking.
  def bring(body)
    log = NoInternet::Log.new(body["log"], event_id: @event.id)
    played = NoInternet::Played.new(body["played"], code: log.end)
    by = users(:organizer_user)
    update = NoInternet::Update.receive(@event, log: log, played: played, by: by)
    site_works
    update.reload.apply!(by: by)
    site_works
    assert_equal "done", update.reload.state
  end

  # Round 1 played and closed on the site, round 2 out.
  def play_on_the_site
    round = @event.rounds.sole
    round.pods.each { |pod| Results::Apply.call(pod: pod, type: "Win", winner: pod.event_participants.first, by: nil) }
    Round.find(round.id).update!(finished_at: Time.current)
    @event.rounds.find_by!(number: 2).update_columns(published: true, started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  # As if the rules it was made with had seated two players of round 2 the other way round.
  def other_rules(file) # rubocop:disable Metrics/AbcSize
    whole = JSON.parse(file.read)
    content = whole["content"]
    first, second = content["played"]["rounds"].last["tables"]
    first["seats"][0], second["seats"][0] = second["seats"][0], first["seats"][0]
    code = NoInternet::Fingerprint.digest(content["played"])
    content["log"]["actions"].last["fingerprint"] = content["log"]["end"] = code
    whole["check"] = Digest::SHA256.hexdigest(JSON.generate(content))
    @downloads.join("other_rules.json").tap { |path| path.write(JSON.generate(whole)) }
  end

  def new_page_on_the_site
    text = NoInternet::Bundle.text
    newer = [text.sub("frozen_string_literal", "frozen_string_literal "), nil]
    newer[1] = Digest::SHA256.hexdigest(newer[0])
    NoInternet::Bundle.instance_variable_set(:@current, newer)
    yield
  ensure
    NoInternet::Bundle.instance_variable_set(:@current, nil)
  end

  def line_says(text)
    visit organizer_tournament_round_path(@event, @event.rounds.first)
    assert_selector LINE, text: text, wait: 25
  end

  def sign_out
    page.evaluate_async_script(<<~JS)
      const [done] = arguments
      const token = document.querySelector("meta[name=csrf-token]")?.content ?? ""
      fetch("/session", { method: "DELETE", headers: { "X-CSRF-Token": token }, redirect: "manual" }).then(() => done())
    JS
    visit root_path
  end
end
