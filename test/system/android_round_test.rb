# frozen_string_literal: true

require "application_system_test_case"

# What five testers found by touch on Android phones (2026-12-23) and must not come back.
class AndroidRoundTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  include ActiveJob::TestHelper

  setup do
    @organizer = event_organizers(:standard_organizer)
    use_phone_viewport(width: 360, height: 760)
  end

  test "sorting still works after another filter and after a first sort" do
    TournamentBuilder.build(players: 2, organizer: @organizer, state: :registration_open)
    visit events_path(sort: "name")
    assert_no_selector "form[data-filter-bar] input[type=hidden][name=sort]", visible: :all

    find("[data-filter-fold-toggle]").click
    find("form[data-filter-bar] select[name=sort] option:last-child").select_option
    last = find("form[data-filter-bar] select[name=sort] option:last-child", visible: :all).value
    assert_current_path(/sort=#{last}/)
  end

  test "a second choice made before the first is answered keeps both" do
    TournamentBuilder.build(players: 2, organizer: @organizer, state: :registration_open)
    visit events_path
    # The first answer never comes: the visit is caught, its address kept.
    urls = page.evaluate_script(<<~JS)
      (() => {
        const seen = [];
        const caught = (event) => { seen.push(event.detail.url); event.preventDefault(); };
        document.addEventListener("turbo:before-visit", caught);
        const form = document.querySelector("form[data-filter-bar]");
        const select = form.querySelector("select[name=sort]");
        select.selectedIndex = select.options.length - 1;
        select.dispatchEvent(new Event("change", { bubbles: true }));
        [...form.querySelectorAll(".seg a")].find((a) => /^\\d{4}$/.test(a.textContent.trim())).click();
        document.removeEventListener("turbo:before-visit", caught);
        return seen;
      })()
    JS
    assert_equal 2, urls.size
    assert_match(/sort=\w+/, urls.last)
    assert_match(/season=\d{4}/, urls.last)
  end

  test "Past tapped before a filter was answered keeps the filter, after an earlier one too" do
    TournamentBuilder.build(players: 2, organizer: @organizer, state: :registration_open)
    visit events_path(sort: "name", country: "", organizer: "")
    urls = page.evaluate_script(<<~JS)
      (() => {
        const seen = [];
        const caught = (event) => { seen.push(event.detail.url); event.preventDefault(); };
        document.addEventListener("turbo:before-visit", caught);
        const select = document.querySelector("form[data-filter-bar] select[name=country]");
        select.append(new Option("Portugal", "PT")); select.value = "PT";
        select.dispatchEvent(new Event("change", { bubbles: true }));
        document.querySelector("form[data-filter-bar] a[href*='filter=past']").click();
        document.removeEventListener("turbo:before-visit", caught);
        return seen;
      })()
    JS
    assert_match(/filter=past/, urls.last)
    assert_match(/country=PT/, urls.last)
    assert_match(/sort=name/, urls.last)
  end

  test "a double tap on Filters does not press what slides in under the finger" do
    visit events_path
    page.execute_script(<<~JS)
      document.querySelector("[data-filter-fold-toggle]")
        .dispatchEvent(new PointerEvent("click", { bubbles: true, cancelable: true, pointerType: "touch" }));
    JS
    assert_equal "none", page.evaluate_script("document.querySelector('.filter-fold-panel').style.pointerEvents")
    sleep 0.6
    assert_equal "", page.evaluate_script("document.querySelector('.filter-fold-panel').style.pointerEvents")
  end

  test "a form sent whole goes once however often it is tapped, and works again after Back" do
    visit new_registration_path
    sent = page.evaluate_script(<<~JS)
      (() => {
        const form = document.querySelector("#signup-form"); let sent = 0;
        window.addEventListener("submit", (event) => { if (!event.defaultPrevented) sent += 1; event.preventDefault(); });
        const tap = () => form.dispatchEvent(new SubmitEvent("submit", { bubbles: true, cancelable: true }));
        tap(); tap(); const twice = sent;
        window.dispatchEvent(new PageTransitionEvent("pageshow", { persisted: true })); tap();
        return [twice, sent];
      })()
    JS
    assert_equal [1, 2], sent
  end

  test "the round clock follows a new round that comes out while the page is open" do
    running_event
    visit play_pairings_path(@tournament.slug)
    first = find("[data-round-clock=search]").text
    page.execute_script(<<~JS)
      const clock = document.querySelector("[data-round-clock=search]");
      clock.dataset.roundTimerStartedAtValue = new Date(Date.now() - 40 * 60000).toISOString();
    JS
    assert_no_selector "[data-round-clock=search]", text: /\A#{first[0, 2]}:/
  end

  test "a page that lost its connection asks for itself again when it comes back" do
    running_event
    visit play_pairings_path(@tournament.slug)
    assert_selector "turbo-cable-stream-source[connected]", visible: :all
    @round.pods.order(:number).first.update_columns(number: 77) # rubocop:disable Rails/SkipsModelValidations
    page.execute_script(<<~JS)
      const stream = document.querySelector("turbo-cable-stream-source");
      stream.removeAttribute("connected"); setTimeout(() => stream.setAttribute("connected", ""), 50);
    JS
    assert_selector "[data-pod-number='77']", wait: 8
  end

  test "the page stays when the network drops again just after coming back, and catches up later" do
    running_event
    visit play_pairings_path(@tournament.slug)
    @round.pods.order(:number).first.update_columns(number: 77) # rubocop:disable Rails/SkipsModelValidations
    page.execute_script(<<~JS)
      const real = window.fetch; let down = 1;
      window.fetch = (url, options) => (String(url).endsWith("/up") && down-- > 0 ? Promise.reject(new TypeError("offline")) : real(url, options));
      const stream = document.querySelector("turbo-cable-stream-source");
      stream.removeAttribute("connected"); setTimeout(() => stream.setAttribute("connected", ""), 50);
    JS
    sleep 2
    assert_no_selector "[data-pod-number='77']"
    assert_selector "[data-pod-number='77']", wait: 8
  end

  test "a result still being sent is not cut by a refresh of the page" do
    running_event
    pod = @round.pods.order(:number).first
    user = pod.event_participants.first.player.user
    user.update!(password: "password123")
    sign_in_as(user)
    visit play_me_path(@tournament.slug)
    page.execute_script(<<~JS)
      const real = window.fetch;
      window.fetch = async (url, options) => {
        if ((options?.method || "").toUpperCase() === "POST") {
          await new Promise((done) => setTimeout(done, 1200));
          if (options.signal?.aborted) throw new DOMException("cut", "AbortError");
        }
        return real(url, options);
      };
      setTimeout(() => Turbo.session.refresh(document.baseURI), 400);
      document.querySelector("[data-report-buttons] button").click();
    JS
    assert_no_selector "[data-report-buttons] button", wait: 8
    assert_not_equal "playing", pod.reload.report_status
  end

  test "a result tapped just after a refresh was asked for, before Turbo starts it, arrives" do
    running_event
    pod = @round.pods.order(:number).first
    user = pod.event_participants.first.player.user
    user.update!(password: "password123")
    sign_in_as(user)
    visit play_me_path(@tournament.slug)
    page.execute_script(<<~JS)
      const real = window.fetch;
      window.fetch = async (url, options) => {
        if ((options?.method || "").toUpperCase() === "POST") {
          await new Promise((done) => setTimeout(done, 700));
          if (options.signal?.aborted) throw new DOMException("cut", "AbortError");
        }
        return real(url, options);
      };
      Turbo.session.refresh(document.baseURI);
      setTimeout(() => document.querySelector("[data-report-buttons] button").click(), 40);
    JS
    assert_no_selector "[data-report-buttons] button", wait: 8
    assert_not_equal "playing", pod.reload.report_status
  end

  # Two results in a row (2026-12-24): the second refresh, asked for while the first was on its way, cut the form sent
  # between them: the round was closed, the page stayed on it with no word.
  test "a result tapped between two refreshes arrives" do
    running_event
    pod = @round.pods.order(:number).first
    user = pod.event_participants.first.player.user
    user.update!(password: "password123")
    sign_in_as(user)
    visit play_me_path(@tournament.slug)
    page.execute_script(<<~JS)
      const real = window.fetch;
      window.fetch = async (url, options) => {
        await new Promise((done) => setTimeout(done, 700));
        if (options?.signal?.aborted) throw new DOMException("cut", "AbortError");
        return real(url, options);
      };
      document.addEventListener("turbo:visit", () => {
        Turbo.session.refresh(document.baseURI);
        setTimeout(() => document.querySelector("[data-report-buttons] button").click(), 40);
      }, { once: true });
      Turbo.session.refresh(document.baseURI);
    JS
    assert_no_selector "[data-report-buttons] button", wait: 8
    assert_not_equal "playing", pod.reload.report_status
  end

  test "a refresh answered by an error keeps the page and is asked for again" do
    running_event
    visit play_pairings_path(@tournament.slug)
    @round.pods.order(:number).first.update_columns(number: 77) # rubocop:disable Rails/SkipsModelValidations
    page.execute_script(<<~JS)
      const real = window.fetch; let bad = 2;
      window.fetch = (url, options) => {
        if (String(url).endsWith("/up") || bad === 0) return real(url, options);
        bad -= 1;
        return Promise.resolve(new Response("<html><body>502</body></html>", { status: 502, headers: { "Content-Type": "text/html" } }));
      };
      window.__same = true; Turbo.session.refresh(document.baseURI);
    JS
    assert_selector "[data-pod-number='77']", wait: 15
    assert page.evaluate_script("window.__same === true"), "the page was loaded whole"
  end

  test "a form sent whole stops a refresh on its way, and no other starts meanwhile" do
    running_event
    visit play_pairings_path(@tournament.slug)
    asked = page.evaluate_async_script(<<~JS)
      const done = arguments[0]; let asked = 0;
      document.addEventListener("turbo:visit", () => { asked += 1; });
      const form = Object.assign(document.createElement("form"), { method: "post" });
      form.dataset.turbo = "false"; document.body.append(form);
      window.addEventListener("submit", (event) => event.preventDefault());
      form.dispatchEvent(new SubmitEvent("submit", { bubbles: true, cancelable: true }));
      Turbo.session.refresh(document.baseURI);
      setTimeout(() => done(asked), 600);
    JS
    assert_equal 0, asked
  end

  test "an open pop-up and what was typed in it stay when the connection comes back" do
    running_event
    sign_in_as(users(:organizer_user))
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    page.execute_script(<<~JS)
      document.querySelector("turbo-frame#modal").innerHTML = '<div data-test-popup><input id="typed" type="text"></div>';
    JS
    find_by_id("typed").set("ana")
    page.execute_script("Turbo.session.refresh(document.baseURI)")
    sleep 1.5
    assert_equal "ana", find_by_id("typed").value
  end

  test "My table brings the new round's banner and clock" do
    running_event
    clear_enqueued_jobs
    me = @round.pods.order(:number).first.event_participants.first
    me.player.user.update!(password: "password123")
    sign_in_as(me.player.user)
    visit play_me_path(@tournament.slug)
    assert_no_selector "turbo-cable-stream-source:not([connected])", visible: :all
    @round.update!(finished_at: Time.current)
    second = @tournament.rounds.reload.find_by(number: 2) || @tournament.rounds.create!(type: SwissRound, number: 2)
    second.update!(published: true, started_at: Time.current)
    3.times { perform_enqueued_jobs }
    assert_selector ".evhead", text: /Round 2/i
  end

  test "a final that comes out while the reader is at the foot of the page shows from the top of the pairings" do
    running_event(players: 40)
    visit play_pairings_path(@tournament.slug)
    page.execute_script("window.scrollTo(0, document.documentElement.scrollHeight)")
    @tournament.rounds.where.not(id: @round.id).destroy_all
    @round.update!(finished_at: Time.current)
    final = @tournament.rounds.reload.find_by(number: 2) || @tournament.rounds.create!(type: SwissRound, number: 2)
    final.pods.order(:number).offset(1).destroy_all
    final.update!(published: true, started_at: Time.current)
    page.execute_script("Turbo.session.refresh(document.baseURI)") # one refresh only
    assert_selector "[data-round-number='2']", visible: :all
    sleep 1
    top = page.evaluate_script("document.querySelector('[data-to-top-anchor]').getBoundingClientRect().top")
    assert_in_delta 133, top, 12
  end

  test "My events: every button holds its words, in Portuguese and Spanish, in both views" do
    running_event
    user = users(:player_one)
    @tournament.event_participants.first.update!(player: user.player)
    sign_in_as(user)
    %w[pt es].product(%w[grid list], [320, 360, 393, 412]).each do |locale, view, width|
      use_phone_viewport(width: width, height: 760)
      visit my_events_path(view: view, locale: locale)
      assert_selector ".me-acts, .lp-evr-live-acts"
      assert_empty page.evaluate_script(<<~JS), "#{locale} #{view} #{width}"
        [...document.querySelectorAll(".me-acts a, .me-acts button, .lp-evr-live-acts a, .lp-evr-live-acts button")]
          .filter((el) => el.getClientRects().length && (el.scrollWidth > el.clientWidth + 1 || el.getBoundingClientRect().right > innerWidth || el.getBoundingClientRect().left < 0))
          .map((el) => el.textContent.trim())
      JS
    end
  end

  test "the pairings search says when nobody matches, byes too" do
    running_event(players: 9)
    visit play_pairings_path(@tournament.slug)
    fill_in "pairings-search", with: "zzzz"
    assert_selector "[data-pairings-no-match]"
    assert_no_selector "[data-byes]"
    assert_no_selector "[data-pairing-table]"
    fill_in "pairings-search", with: ""
    assert_selector "[data-pairing-table]"
    assert_no_selector "[data-pairings-no-match]"
  end

  test "the organizer's forms never get wider than the phone, whatever the picture's file is called" do
    sign_in_as(users(:organizer_user))
    visit new_organizer_tournament_path
    page.execute_script(<<~JS)
      document.querySelectorAll("[data-event-form] .file-field *").forEach((el) => {
        if (!el.children.length && el.textContent.trim()) el.textContent = "Screenshot_20261223_201530_com.android.chrome_long_name.jpg";
      });
    JS
    right = page.evaluate_script("document.querySelector('[data-event-form]').getBoundingClientRect().right")
    assert_operator right, :<=, 360
  end

  private

  def running_event(players: 8)
    @tournament = TournamentBuilder.build(players: players, organizer: @organizer)
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: 10.minutes.ago)
  end
end
