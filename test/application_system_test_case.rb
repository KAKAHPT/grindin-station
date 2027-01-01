# frozen_string_literal: true

require "test_helper"

# Every worker drives its own headless Chrome. One per processor starves them (clicks race the page and tests fail
# at random, on a laptop and on the CI runner alike); two are stable and no slower. PARALLEL_WORKERS overrides.
ActiveSupport::TestCase.parallelize(workers: 2)

# chromedriver 156 reports an element replaced by a Turbo render as UnknownError ("Node with given id does not
# belong to the document"), not StaleElementReferenceError: retry only those; any other UnknownError raises at once.
module RetryDetachedNodes
  DETACHED = /does not belong to the document|stale|detached|not attached/i

  def catch_error?(error, errors = nil)
    return true if super
    return false unless error.is_a?(Selenium::WebDriver::Error::UnknownError) && DETACHED.match?(error.message)

    errors.nil? || errors.include?(Selenium::WebDriver::Error::StaleElementReferenceError)
  end
end
Capybara::Node::Base.prepend(RetryDetachedNodes)

# Chrome 158 refuses the "*" origin Capybara 3.40 passes to Storage.clearDataForOrigin when it resets a session
# ("* is not a valid URL"), so every test errored in teardown. Cookies are cleared for the whole browser and the
# other storage (local storage) for the test server's own origin, the only one the tests visit.
module ClearStorageWithoutWildcardOrigin
  def execute_cdp(cmd, params = {})
    return super unless cmd == "Storage.clearDataForOrigin" && params[:origin] == "*"

    super("Network.clearBrowserCookies")
    other = params[:storageTypes].split(",") - ["cookies"]
    super(cmd, origin: Capybara.current_session.server.base_url, storageTypes: other.join(",")) if other.any?
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ClearStorageWithoutWildcardOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  SCREEN = [1280, 960].freeze

  # Chrome's password manager flags the fixtures' "password123" as leaked and its dialog swallows every
  # click after signing in, so it is switched off.
  driven_by :selenium, using: :headless_chrome, screen_size: SCREEN do |options|
    options.add_preference("credentials_enable_service", false)
    options.add_preference("profile.password_manager_enabled", false)
    options.add_preference("profile.password_manager_leak_detection", false)
    options.add_argument("--disable-features=PasswordLeakDetection,PasswordManagerOnboarding")
    options.add_option("goog:loggingPrefs", { browser: "ALL" }) # console messages, read by the CSP test
  end

  # No test may leave an uncaught JavaScript error in the browser console (reading the log also empties it, so the
  # next test starts clean). Turbo's own "signal is aborted" is left out: it is Turbo cancelling its fetch when a
  # test leaves the page mid-load, not a page error (it failed CI on main once, 2026-12-07).
  TURBO_ABORT = /turbo\.min-\h+\.js .*Uncaught DOMException: signal is aborted/
  teardown do
    uncaught = page.driver.browser.logs.get(:browser).map(&:message).grep(/Uncaught/).grep_v(TURBO_ABORT)
    assert_empty uncaught, "JavaScript errors in the browser console"
  end

  # A screen size set over CDP stays on the browser between tests, so it is put back in this session, whoever set it,
  # and in every other one that was a phone.
  teardown do
    [Capybara.session_name, *@phone_sessions].uniq.each do |name|
      Capybara.using_session(name) { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }
    end
  end

  # A window resized by a test stays so for the next test in the same browser: a 390 px test left it at 500 px
  # (Chrome's smallest) and the computer-width tests that came after it failed at random on CI (2026-12-17).
  teardown do
    window = page.driver.browser.manage.window
    window.resize_to(*SCREEN) unless window.size.to_a == SCREEN
  end

  private

  # The site asks its questions in its own window (app/javascript/ask.js), not in the browser's: the same two names as
  # Capybara's, which wait for a window the site no longer opens.
  def accept_confirm(text = nil, **, &block) = answer_ask("yes", text, &block)
  def dismiss_confirm(text = nil, **, &block) = answer_ask("no", text, &block)

  def answer_ask(answer, text)
    yield
    # The window hangs from <html>, outside whatever part of the page the test is working in.
    button = page.document.find("dialog[data-ask]", text: text).find("[data-ask-#{answer}]")
    button[:class].include?("ask-hold") ? hold(button) : button.click
    page.document.assert_no_selector("dialog[data-ask]")
  end

  # A yes that is held down until it fills (data-ask-hold).
  def hold(button, seconds: 1.7)
    page.driver.browser.action.click_and_hold(button.native).perform
    sleep seconds
    page.driver.browser.action.release.perform
  end

  # Waits for the sign-in redirect so the next visit does not race the session cookie.
  def sign_in_as(user, password: "password123")
    visit new_session_path
    fill_in "session_email_address", with: user.email_address
    fill_in "session_password", with: password
    click_button "Sign in"
    assert_text I18n.t("flash.notice.signed_in")
  end

  # Safari on an iPhone is the browser that knows -webkit-touch-callout; what is only for iPhones asks for it. For the
  # page on screen: call it after the visit.
  def as_iphone
    page.execute_script(<<~JS)
      const supports = CSS.supports.bind(CSS);
      CSS.supports = (name, value) => name === "-webkit-touch-callout" || supports(name, value);
    JS
  end

  # Player pages are built for phones; organizer flows keep the default desktop window. Headless Chrome will not
  # shrink the window below 500 px, so the phone is emulated (CDP device metrics) for the current session.
  def use_phone_viewport(width: 390, height: 844)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: height, deviceScaleFactor: 2, mobile: true)
    (@phone_sessions ||= []) << Capybara.session_name
    assert_equal width, page.evaluate_script("screen.width")
  end
end
