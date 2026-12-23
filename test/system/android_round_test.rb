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
