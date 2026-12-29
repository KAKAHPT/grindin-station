# frozen_string_literal: true

require "application_system_test_case"

# The account's Phone notices switch in a real browser (2026-12-22): it shows what the browser is really in, the worker
# under the site's content policy, turning on and off. The browser's own push service is replaced: tests reach no
# outside host.
class PhoneNoticesCardTest < ApplicationSystemTestCase # rubocop:disable Metrics/ClassLength -- one test per state
  include PushDevices

  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148"

  SUBSCRIBE = <<~JS
    window.PushManager.prototype.subscribe = async (options) => {
      window.__key = options.applicationServerKey.length;
      return { toJSON: () => ({ endpoint: "https://fcm.googleapis.com/fcm/send/browser",
                                keys: { p256dh: "%<p256dh>s", auth: "%<auth>s" } }) };
    };
    Notification.requestPermission = async () => "%<answer>s";
  JS

  setup do
    ENV["VAPID_PRIVATE_KEY"] = VAPID
    @user = users(:player_one)
    sign_in_as(@user)
    use_phone_viewport
  end

  teardown do
    ENV.delete("VAPID_PRIVATE_KEY")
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
    assert_selector reason("install"), text: "Add to Home Screen"
    assert_selector "#{SWITCH}:disabled"
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end

  private

  # Turned on through the page, as a person does.
  def push_here
    visit account_path(section: "phone")
    browser_answers("granted")
    find(SWITCH).click
    assert_selector "[data-flash=bell_notice]", text: "Notices are on for this device."
  end
end
