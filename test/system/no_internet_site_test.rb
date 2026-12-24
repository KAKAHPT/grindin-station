# frozen_string_literal: true

require "application_system_test_case"
require_relative "../support/no_internet_event"

# Emergency mode on the site's own pages, in a browser: the line under the round page's bar (what this computer keeps,
# and the copy made anew after each change) and what everybody sees when a computer takes the event.
class NoInternetSiteTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper
  include NoInternetEvent

  LINE = "[data-controller=no-internet-line]"

  # As the emergency page leaves this browser once the computer is ready (ready.js). arguments[1]: changed facts.
  PREPARE = <<~JS
    const [event, facts, done] = arguments
    const line = document.querySelector("[data-controller=no-internet-line]").dataset
    const work = async () => {
      const { Store } = await import(line.noInternetLineStoreValue)
      const store = await Store.open()
      const kept = store.event(event)
      const answer = await (await fetch(line.noInternetLineCopyValue, { headers: { Accept: "application/json" } })).json()
      await kept.refresh(answer)
      await kept.tested(answer.copy, answer.engine)
      await kept.change(facts)
      await (await caches.open("no-internet")).put("/no-internet/current", new Response(answer.page))
      store.close?.()
    }
    work().then(() => done("ready"), (error) => done(String(error)))
  JS
  KEPT = <<~JS
    const [event, done] = arguments
    const { noInternetLineStoreValue: address } = document.querySelector("[data-controller=no-internet-line]").dataset
    import(address).then(({ Store }) => Store.open()).then((store) => store.event(event).read())
      .then((kept) => done(kept && { taken_at: kept.taken_at, results: kept.copy.rounds.at(-1).results.length }))
  JS
  # Where the page's first table is: nothing may move it.
  FIRST_TABLE = "document.querySelector('[id^=pod_]').getBoundingClientRect().top + window.scrollY"

  setup do
    @event = running_event
    @round = @event.rounds.first
    @pod = @round.pods.order(:number).first
    @player = @pod.seatings.order(:order).first.event_participant
    @player.player.user.update!(password: "password123")
    clear_enqueued_jobs
  end

  test "a computer that was never prepared is told to, and learns what it is for" do
    open_round_page

    within(LINE) do
      assert_text "No internet? Prepare this computer before you need it."
      assert_operator find_link("Prepare")[:href], :end_with?, "/no-internet/##{@event.id}"
      assert_no_link "Emergency mode"
      click_button "What is this?"
      assert_selector "dialog[open]", text: "one button updates the tournament online"
      click_button "Close"
      assert_no_selector "dialog[open]"
    end
    assert_nil page.evaluate_script("localStorage.getItem('no_internet')")
  end

  test "a prepared computer says so, with the hour of its copy, which follows every result" do
    open_round_page
    top = page.evaluate_script(FIRST_TABLE)
    prepare(taken_at: 2.hours.ago.iso8601)
    first = kept
    visit organizer_tournament_round_path(@event, @round)

    assert_selector LINE, text: "Ready for no internet"
    assert_link "Emergency mode"
    assert_in_delta top, page.evaluate_script(FIRST_TABLE), 0.5
    assert_kept { |now| now["taken_at"] > first["taken_at"] }
    assert_equal 0, kept["results"]
    page.execute_script("document.querySelector(arguments[0]).seen = true", LINE)
    within("#pod_#{@pod.id}") do
      find("li", text: @player.name).click
      find("[data-action='pod-result#confirm']").click
      assert_text(/finished/i)
    end

    assert_selector LINE, text: "Ready for no internet"
    assert page.evaluate_script("document.querySelector(arguments[0]).seen", LINE), "the line stays through the refresh"
    assert_kept(wait: 25) { |now| now["results"] == 4 }
    hour = Time.iso8601(kept["taken_at"]).in_time_zone(@event.local_zone).strftime("%H:%M")

    assert_selector LINE, text: "copy from #{hour}"
  end

  test "a copy of another day has its date, and new rules on the site ask for a new preparation" do
    open_round_page
    prepare(taken_at: "2026-01-02T15:42:00Z")
    without_internet { visit_line }

    assert_selector LINE, text: "copy from 2 Jan, 15:42"
    prepare(engine: "older")
    visit_line

    assert_selector LINE, text: "The site was updated. Prepare this computer again."
    assert_link "Prepare"
  end

  test "a computer that went on by itself keeps its own tournament" do
    open_round_page
    prepare(running: true)
    before = kept
    visit_line

    assert_selector LINE, text: "This event went on in this computer. The site does not have it yet."
    assert_link "Emergency mode"
    sleep 4 # longer than the line waits before it asks for a copy

    assert_equal before, kept
  end

  # Turbo changes the page and keeps the rule for scripts of the first one.
  test "come to from a public page without a reload, the line works, and the emergency page after it" do
    sign_in_as(users(:organizer_user))
    visit play_event_path(@event.slug)
    forget_the_page
    browser_log
    2.times do
      page.execute_script("Turbo.visit(arguments[0])", organizer_tournament_round_path(@event, @round))
      assert_selector "#{LINE}[data-shown=prepare]"
      page.execute_script("Turbo.visit(arguments[0])", play_event_path(@event.slug))
      assert_no_selector LINE, visible: :all
    end
    page.execute_script("Turbo.visit(arguments[0])", organizer_tournament_round_path(@event, @round))
    within(LINE) { click_link "Prepare" }

    assert_text "This computer is ready.", wait: 40
    assert_empty browser_log.grep(/no.internet.*Content.Security.Policy/i)
    forget_the_page
  end

  test "with the browser's storage closed the round page works as ever" do
    open_round_page
    prepare
    script = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: <<~JS)
      indexedDB.open = () => { throw new DOMException("no", "SecurityError") }
    JS
    visit_line

    assert_selector LINE, text: "Prepare this computer"
    assert_selector "#pod_#{@pod.id}"
  ensure # the browser is the next test's too
    page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"])
  end

  test "set from a phone: the player's table changes at once, and again when the event is taken back" do # rubocop:disable Metrics/BlockLength -- one afternoon
    in_session(:player, @player.player.user) do
      visit play_me_path(@event.slug)
      assert_button "I won"
      assert_no_selector "[data-no-internet-held]"
      connected
    end
    in_session(:organizer, users(:organizer_user), phone: true) do
      visit organizer_tournament_round_path(@event, @round)
      assert_no_selector LINE
      assert_no_text "A computer is running this event"
      find("[data-hero-menu] summary").click
      accept_confirm(/Players will read/) { click_button "The internet went: tell the players" }
      assert_selector "[data-no-internet-held]", text: /Since .+ by #{users(:organizer_user).name}/
      assert_no_link "Emergency mode"
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    end
    send_all
    Capybara.using_session(:player) do
      assert_selector "[data-no-internet-held]", text: "give your result to the organizer."
      assert_no_button "I won"
      assert_no_button "Call a judge"
    end
    Capybara.using_session(:organizer) do
      accept_confirm(/The site stopped at round 1/) { click_button "Take the event back" }
      assert_no_selector "[data-no-internet-held]"
    end
    send_all
    Capybara.using_session(:player) do
      assert_no_selector "[data-no-internet-held]"
      assert_button "I won"
    end
  end

  private

  def open_round_page
    sign_in_as(users(:organizer_user))
    visit_line
  end

  # The line has decided what to say.
  def visit_line
    visit organizer_tournament_round_path(@event, @round)
    assert_selector "#{LINE}[data-shown]"
  end

  # What the emergency page, or a test that says it was there, left in the browser, which every test shares.
  def forget_the_page
    page.evaluate_async_script(<<~JS)
      const done = arguments[0]
      navigator.serviceWorker.getRegistrations().then((all) => Promise.all(all.map((one) => one.unregister())))
        .then(() => caches.keys()).then((names) => Promise.all(names.map((name) => caches.delete(name)))).then(() => done(true))
    JS
  end

  def browser_log = page.driver.browser.logs.get(:browser).map(&:message)

  def prepare(**facts)
    assert_equal "ready", using_wait_time(30) { page.evaluate_async_script(PREPARE, @event.id, facts) }
  end

  def kept = page.evaluate_async_script(KEPT, @event.id)

  def assert_kept(wait: 8)
    limit = Time.current + wait
    sleep 0.3 until yield(kept) || Time.current > limit

    assert yield(kept), kept.inspect
  end

  # The copy cannot be asked for; the page itself opens.
  def without_internet
    page.driver.browser.execute_cdp("Network.enable")
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: ["*/no-internet/events/*"])
    yield
  ensure
    page.driver.browser.execute_cdp("Network.setBlockedURLs", urls: [])
  end

  def in_session(name, user, phone: false)
    Capybara.using_session(name) do
      use_phone_viewport if phone
      sign_in_as(user)
      yield
    end
  end

  def connected
    assert_selector "turbo-cable-stream-source[connected]", visible: :all, minimum: 2
  end

  def send_all
    3.times { perform_enqueued_jobs }
  end
end
