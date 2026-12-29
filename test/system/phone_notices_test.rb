# frozen_string_literal: true

require "application_system_test_case"

# The account's Phone notices switch in a real browser (2026-12-22): it shows what the browser is really in, the worker
# under the site's content policy, turning on and off. The browser's own push service is replaced: tests reach no
# outside host.
class PhoneNoticesCardTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one test per state
  include PushDevices

  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148"

  ANDROID = "Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Chrome/140.0.0.0 Mobile Safari/537.36"
  HOME = "[data-home-screen]"

  SUBSCRIBE = <<~JS
    window.PushManager.prototype.subscribe = async (options) => {
      window.__key = options.applicationServerKey.length;
      return { toJSON: () => ({ endpoint: "https://fcm.googleapis.com/fcm/send/browser",
                                keys: { p256dh: "%<p256dh>s", auth: "%<auth>s" } }) };
    };
    Notification.requestPermission = async () => "%<answer>s";
  JS

  # This Chrome offers the Home screen by itself too: only what offer() sends counts.
  OFFERS = <<~JS
    addEventListener("beforeinstallprompt", (event) => { if (event.isTrusted) event.stopImmediatePropagation(); });
    window.offer = (outcome) => {
      const event = new Event("beforeinstallprompt", { cancelable: true });
      event.prompt = async () => {
        if (outcome === "broken") throw new Error("used");
        window.asked = (window.asked || 0) + 1;
      };
      event.userChoice = Promise.resolve({ outcome });
      window.dispatchEvent(event);
      window.quiet = event.defaultPrevented;
    };
  JS

  setup do
    ENV["VAPID_PRIVATE_KEY"] = VAPID
    @user = users(:player_one)
    sign_in_as(@user)
    use_phone_viewport
  end

  teardown do
    ENV.delete("VAPID_PRIVATE_KEY")
    if @before_page
      page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @before_page)
    end
    page.execute_script(<<~JS)
      navigator.serviceWorker?.getRegistrations().then((all) => all.forEach((one) => one.unregister()));
    JS
  end

  SWITCH = "[data-account-phone-notices] input.switch"

  def reason(state) = "[data-account-phone-notices] [data-state=#{state}]"

  def browser_answers(answer)
    page.execute_script(format(SUBSCRIBE, p256dh: P256DH, auth: AUTH, answer: answer))
  end

  test "turning on registers the worker, asks the browser and keeps the device" do
    visit account_path(section: "phone", locale: :pt)
    assert_selector "#{SWITCH}:not(:checked):not(:disabled)"
    assert_no_selector "[data-account-phone-notices] [data-state]"
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    browser_answers("granted")
    find("label.switch-row", text: "Avisos neste dispositivo").click

    assert_selector "[data-flash=bell_notice]", text: "Avisos ligados neste dispositivo."
    row = @user.push_subscriptions.sole
    assert_equal ["https://fcm.googleapis.com/fcm/send/browser", "pt"], [row.endpoint, row.locale]
    worker = page.evaluate_async_script(<<~JS)
      const done = arguments[0];
      navigator.serviceWorker.ready.then((found) => done(found.active.scriptURL));
    JS
    assert worker.end_with?("/service-worker.js"), worker
  end

  # The same address serves every round, the page may have been asleep since the last one, and a window's address, as
  # the worker sees it, is the one it was opened at, whatever page Turbo shows in it now.
  test "a tapped notice takes the window that is open to its page, freshly loaded" do
    visit root_path
    target = "#{page.current_url.chomp('/')}/account?locale=en"
    sent = page.evaluate_async_script(<<~JS, target)
      const [target, done] = arguments;
      const handlers = {};
      const home = target.split("/account")[0];
      const shown = [];
      const open = { url: home + "/account", focus: async () => open, postMessage: (data) => shown.push(data) };
      const self = { location: { origin: home }, addEventListener: (name, handler) => { handlers[name] = handler; },
                     clients: { matchAll: async () => [{ url: home + "/events" }, open],
                                openWindow: async (url) => shown.push({ opened: url }) } };
      #{Rails.root.join('app/views/pwa/service-worker.js').read}
      const tap = (url) => new Promise((resolve) => handlers.notificationclick({
        notification: { close() {}, data: { url } }, waitUntil: (work) => work.then(resolve) }));
      tap("/account?locale=en").then(() => tap("/decks")).then(() => done(shown));
    JS
    assert_equal target, sent.first["visit"]
    assert sent.second["opened"].end_with?("/decks"), sent.inspect

    page.execute_script(<<~JS, target)
      navigator.serviceWorker.dispatchEvent(new MessageEvent("message", { data: { visit: arguments[0] } }));
    JS
    assert_selector "[data-account=profile]"
  end

  test "a refused question leaves it off and stores nothing" do
    visit account_path(section: "phone")
    browser_answers("denied")
    find(SWITCH).click
    assert_selector "#{SWITCH}:not(:checked):not(:disabled)"
    assert_empty @user.push_subscriptions
  end

  test "blocked in the browser, the switch goes back and the page says why" do
    visit account_path(section: "phone")
    browser_answers("denied")
    page.execute_script('Object.defineProperty(Notification, "permission", { get: () => "denied" })')
    find(SWITCH).click
    assert_selector "#{SWITCH}:not(:checked):disabled"
    assert_selector "[role=status] [data-state=blocked]", text: "are blocked on this device"
  end

  test "the switch turns them off, and a browser that lost its address shows off" do
    push_here
    page.execute_script(<<~JS)
      PushManager.prototype.getSubscription = async () => ({});
      navigator.serviceWorker.register("/service-worker.js");
    JS
    visit account_path(section: "phone")
    assert_selector "#{SWITCH}:not(:checked):not(:disabled)"
    page.execute_script(<<~JS)
      navigator.serviceWorker.getRegistration = async () => ({ pushManager: { getSubscription: async () => ({}) } });
      document.querySelector("[data-controller=phone-notices]").dataset.controller = "";
    JS
    page.execute_script('document.querySelector("[data-account-phone-notices]").dataset.controller = "phone-notices"')
    assert_selector "#{SWITCH}:checked"
    find(SWITCH).click
    assert_selector "[data-flash=bell_notice]", text: "Notices are off for that device."
    assert_empty @user.push_subscriptions
  end

  test "an iPhone in a browser tab is told to add the site to the Home Screen, and the switch stays off" do
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: IPHONE)
    visit account_path(section: "phone")
    assert_selector HOME, text: "tap Share, then Add to Home Screen. For notices, open the new icon and turn them on"
    assert_no_selector HOME, text: "Android"
    assert_no_selector "#{HOME} button"
    assert_selector "#{SWITCH}:disabled"
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  test "an Android phone reads where it is in the browser's menu, and gets a button once the browser offers it" do
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: ANDROID)
    before_page(OFFERS)
    visit account_path(section: "phone")
    assert_selector HOME, text: "On Android, open the browser menu and tap Add to Home screen or Install app."
    assert_no_selector HOME, text: "iPhone"
    assert_no_selector "#{HOME} button"

    %w[dismissed accepted].each do |outcome|
      page.execute_script("offer('#{outcome}')")
      assert_no_selector HOME, text: "browser menu"
      click_button "Add to Home screen"
      assert_no_selector "#{HOME} button"
    end
    assert_equal [2, true], page.evaluate_script("[window.asked, window.quiet]")
    assert_selector HOME, text: "Added. Open Grindin Station from the new icon."
    assert_no_selector HOME, text: "browser menu"
    # Still so when the page comes back, as after turning the notices on.
    browser_answers("granted")
    find(SWITCH).click
    assert_selector "[data-flash=bell_notice]", text: "Notices are on for this device."
    assert_selector HOME, text: "Added. Open Grindin Station from the new icon."
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  test "added from the browser's own menu, or with a question that no longer works, the button goes" do
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: ANDROID)
    before_page(OFFERS)
    visit account_path(section: "phone")
    page.execute_script("offer('broken')")
    click_button "Add to Home screen"
    assert_selector HOME, text: "On Android, open the browser menu"
    assert_no_selector "#{HOME} button"

    page.execute_script("offer('accepted')")
    assert_selector "#{HOME} button"
    page.execute_script("window.dispatchEvent(new Event('appinstalled'))")
    assert_no_selector "#{HOME} button"
    assert_selector HOME, text: "Added."
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  test "a computer reads both, and nothing passes the screen in the three languages" do
    visit account_path(section: "phone")
    assert_selector HOME, text: /Android.*iPhone/m
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: ANDROID)
    %w[en pt es].each do |locale|
      use_phone_viewport(width: 360)
      visit account_path(section: "phone", locale: locale)
      assert_selector HOME
      assert_equal 0, page.evaluate_script(<<~JS), locale
        [...document.querySelectorAll("#{HOME}, #{HOME} *")].filter((el) => el.getBoundingClientRect().right > innerWidth).length
      JS
    end
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  test "opened from the Home screen it says nothing more about it" do
    before_page("Object.defineProperty(navigator, 'standalone', { value: true })")
    visit account_path(section: "phone")
    assert_selector SWITCH
    assert_no_selector HOME
  end

  private

  # Runs in every page before its own scripts, until the test ends.
  def before_page(script)
    added = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: script)
    @before_page = added["identifier"]
  end

  # Turned on through the page, as a person does.
  def push_here
    visit account_path(section: "phone")
    browser_answers("granted")
    find(SWITCH).click
    assert_selector "[data-flash=bell_notice]", text: "Notices are on for this device."
  end
end
