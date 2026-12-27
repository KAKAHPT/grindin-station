# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-24: every short notice shows in the top right corner under the top bar, the same on every page. A
# notice leaves by itself after four seconds, an alert stays until it is closed.
class NoticesCornerTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength
  LONG = "A mesa 4 já está fixa para outro jogador. " * 5

  setup do
    @tournament = TournamentBuilder.build(players: 16, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
  end

  test "the same corner on a public page, an event page and Organizer mode, scrolled or not" do
    sign_in_as users(:organizer_user)
    assert_corner # Home, scrolled to the top

    visit play_me_path(@tournament.slug) # not a player: sent to the event page with a notice
    assert_selector "[data-flash=bell_notice]", text: I18n.t("play.not_a_participant")
    page.execute_script("window.scrollTo(0, 400)")
    assert_corner

    refused_in_organizer_mode
    page.execute_script("window.scrollTo(0, 300)")
    assert_corner
  end

  test "on a phone it is as wide as its words, clear of the menu's handle, under the test site's strip too" do
    use_phone_viewport(width: 320, height: 640)
    sign_in_as users(:organizer_user)
    with_env("GS_STAGING" => "1", "STAGING_PASSWORD" => "correct-horse-staple") do
      page.driver.browser.execute_cdp("Network.enable")
      auth = ActionController::HttpAuthentication::Basic.encode_credentials(Staging::USER, "correct-horse-staple")
      page.driver.browser.execute_cdp("Network.setExtraHTTPHeaders", headers: { "Authorization" => auth })
      refused_in_organizer_mode
      assert_selector "[data-staging-strip]"
      page.execute_script("document.querySelector('.notice-text').textContent = arguments[0]", LONG)
      assert_corner(margin: 12)
      assert_equal 32, rect(find("[data-flash]"))["left"]
      page.execute_script("document.querySelector('.notice-text').textContent = 'Saved.'")
      assert_operator rect(find("[data-flash]"))["width"], :<, 170
      assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 320
    ensure
      page.driver.browser.execute_cdp("Network.setExtraHTTPHeaders", headers: {})
    end
  end

  test "an alert has a button a finger can hit, and nothing is left in the way once it is closed" do
    sign_in_as users(:organizer_user)
    refused_in_organizer_mode
    close = find("[data-flash=alert] button")
    assert(close.evaluate_script("[this.offsetWidth, this.offsetHeight]").all? { |side| side >= 44 })
    spot = close.evaluate_script("(r => [r.x + 22, r.y + 22])(this.getBoundingClientRect())")
    close.click

    assert_no_selector "[data-flash]"
    assert page.evaluate_script("!document.elementFromPoint(#{spot.join(',')}).closest('#notices')")
  end

  # Owner, 2026-12-27: it was large and had much colour. The colour is only in the symbol.
  test "a small plain box, one line high, the same for both, with a green tick or a red cross" do
    sign_in_as users(:organizer_user)
    show_notices(notice: "Saved.", alert: "Not saved.")
    look = page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-flash]")].map((el) => {
        const box = getComputedStyle(el), mark = getComputedStyle(el.querySelector("svg"));
        return [box.backgroundImage, box.backgroundColor, box.borderColor, box.fontSize, box.fontWeight, mark.stroke,
                el.offsetHeight <= 46, el.scrollHeight <= el.clientHeight];
      })
    JS
    same = ["none", "rgb(35, 39, 45)", "rgba(255, 255, 255, 0.12)", "14px", "500"]
    assert_equal [[*same, "rgb(74, 222, 128)", true, true], [*same, "rgb(248, 113, 113)", true, true]], look
  end

  test "an alert stays through someone else's change and is not shown again on the way back" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_round_path(@tournament, @round)
    show_notices(alert: "Not saved")
    page.execute_script(<<~JS)
      document.addEventListener("turbo:morph", () => document.documentElement.dataset.morphed = "1", { once: true });
      Turbo.session.refresh(location.href);
    JS
    assert_selector "html[data-morphed]", visible: :all
    assert_selector "[data-flash=alert]", text: "Not saved"

    page.execute_script("Turbo.visit(arguments[0])", events_path)
    assert_current_path events_path
    page.go_back
    assert_selector "#pod_#{@round.pods.first.id}"
    assert_no_selector "[data-flash]"
  end

  test "an alert stays when the rules are read before trying again, and once closed it is not back on the way back" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), rules: "No proxies.")
    sign_in_as users(:player_one)
    visit league_path(league.slug)
    show_notices(alert: "Not registered")
    find("a[data-read-rules]").click
    assert_current_path(/#league-rules/, url: true)
    sleep 0.5 # Turbo stores the page a moment after the tap
    assert_selector "[data-flash=alert]", text: "Not registered", wait: 0

    find("[data-flash=alert] button").click
    page.go_back
    assert_no_current_path(/#league-rules/, url: true)
    sleep 0.5 # the stored page is drawn
    assert_no_selector "[data-flash]"
  end

  test "a message sent from its dialog adds its notice and leaves an alert on screen alone" do
    sign_in_as users(:organizer_user)
    visit organizer_tournament_event_participants_path(@tournament, layout: "application")
    show_notices(alert: "Table 3 is already fixed")
    2.times do
      find("[data-message-open=players]").click
      find("[data-message-dialog=players] textarea").set("Lunch until 14:00")
      find("[data-message-dialog=players] [data-message-send]").click
      assert_no_selector "[data-message-dialog=players]"
    end
    assert_selector "[data-flash=notice]", count: 1, text: I18n.t("flash.notice.event_message_sent", count: 16)
    assert_selector "[data-flash=alert]", text: "Table 3 is already fixed"
  end

  test "a notice waits while the pointer is on it, then has its whole time again" do
    sign_in_as users(:organizer_user)
    show_notices(notice: "Saved", after: 600)
    find("[data-flash=notice]").hover
    sleep 1.2
    assert_selector "[data-flash=notice]", wait: 0

    find("footer", match: :first).hover
    assert_no_selector "[data-flash=notice]", wait: 3
  end

  test "several stand one under the other, below the bell's pop-up and the phone's menu" do
    sign_in_as users(:organizer_user)
    show_notices(alert: LONG, bell_notice: "Decklist saved")
    first, second = all("[data-flash]").map { |notice| rect(notice) }
    assert_operator (second["top"] - first["bottom"]).round(1), :>=, 8 # the browser rounds the 6th decimal

    show_notices(alert: LONG)
    find("[data-notifications-bell]").click
    assert_on_top "#notifications-popover"
    find("[data-notifications-bell]").click

    use_phone_viewport(width: 390, height: 844)
    visit current_path
    show_notices(alert: LONG)
    find(".topbar-burger").click
    assert_selector ".topbar-panel[data-open=true]"
    sleep 0.3 # it slides in
    assert_on_top ".topbar-panel, .topbar-shade"
  end

  private

  # An address of Organizer mode the viewer may not open: back to the dashboard with an alert.
  def refused_in_organizer_mode
    visit organizer_tournament_path("not-there")
    assert_selector "[data-flash=alert]", text: I18n.t("flash.alert.not_allowed")
  end

  # Drawn as the server draws them, without an action of its own for each.
  def show_notices(after: nil, **messages)
    html = ApplicationController.render(partial: "shared/notices", locals: { messages: messages })
    html = html.gsub(/after-value="\d+"/, "after-value=\"#{after}\"") if after
    page.execute_script("document.getElementById('notices').innerHTML = arguments[0]", html)
    assert_selector "[data-flash]", count: messages.size
  end

  def assert_corner(margin: 16)
    sleep 0.35 # it comes in from a little above
    box = rect(find("[data-flash]"))
    bar = rect(find("[data-topbar]"))
    assert_in_delta bar["right"] - margin, box["right"], 1
    assert_operator bar["top"], :>=, 0 # the bar itself is in sight
    assert_in_delta bar["bottom"] + 12, box["top"], 11
  end

  def rect(element) = element.evaluate_script("this.getBoundingClientRect().toJSON()")

  # At the middle of the notice, what a finger would touch belongs to the given part of the page.
  def assert_on_top(selector)
    on_top = page.evaluate_script(<<~JS, selector)
      (() => {
        const r = document.querySelector("[data-flash]").getBoundingClientRect();
        return Boolean(document.elementFromPoint(r.left + r.width / 2, r.top + 20).closest(arguments[0]));
      })()
    JS
    assert on_top, "#{selector} is behind the notice"
  end
end
