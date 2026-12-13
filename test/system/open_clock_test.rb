# frozen_string_literal: true

require "application_system_test_case"

# Open clock (organizer tabs) opens the TV screen in its own window. On an iPhone that window is a Safari tab, and a
# second tap loaded the screen again in the old tab behind the page, so nothing seemed to open (owner, 2026-12-06).
# On a touch screen every tap closes the clock tab it opened before and opens a fresh one in front; with a mouse the
# named window is reused (it may sit on the TV) and brought to the front.
class OpenClockTest < ApplicationSystemTestCase
  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    sign_in_as(users(:organizer_user))
  end

  # Touch emulation outlives the test in the shared browser; left on, a later mouse test ran as a touch screen.
  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
  end

  test "on a phone each tap opens a fresh clock tab and closes the one before" do
    use_phone_viewport(width: 390, height: 844)
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true, maxTouchPoints: 5)
    visit organizer_tournament_path(@tournament)
    assert page.evaluate_script("matchMedia('(pointer: coarse)').matches"), "a touch screen is emulated"
    record_window_open

    2.times { tap_open_clock }

    calls = page.evaluate_script("window.__opens")
    assert_equal 2, calls.size
    screen = play_screen_path(@tournament.slug)
    assert(calls.all? { |call| call["target"] == "_blank" && call["url"].end_with?(screen) })
    assert_equal [true, false], page.evaluate_script("window.__windows.map((w) => w.closed)")
  end

  test "with a mouse the clock window keeps its name and comes to the front on every click" do
    visit organizer_tournament_path(@tournament)
    record_window_open

    2.times { tap_open_clock }

    assert_equal %w[grindin_clock grindin_clock], page.evaluate_script("window.__opens.map((call) => call.target)")
    assert_equal [1, 1], page.evaluate_script("window.__windows.map((w) => w.focused)")
  end

  private

  # Replaces window.open with a recorder returning stand-in windows, so the test sees where each tap went.
  def record_window_open
    page.execute_script(<<~JS)
      window.__opens = [];
      window.__windows = [];
      window.open = (url, target) => {
        window.__opens.push({ url: String(url), target });
        const win = { closed: false, focused: 0, close() { this.closed = true }, focus() { this.focused += 1 } };
        window.__windows.push(win);
        return win;
      };
    JS
  end

  # Open clock lives in the banner's Actions menu (owner, 2026-12-13), which a pick closes.
  def tap_open_clock
    open = page.evaluate_script("document.querySelector('[data-hero-menu]').open")
    find("[data-hero-menu] summary").click unless open
    find("[data-open-clock]", visible: :visible, match: :first).click
  end
end
