# frozen_string_literal: true

require "application_system_test_case"

# The account's Phone notices card in a real browser (owner, 2026-12-22): one state at a time, the worker under the
# site's content policy, and turning on. The browser's own push service is replaced: tests reach no outside host.
class PhoneNoticesCardTest < ApplicationSystemTestCase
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

  def card(state) = "[data-account-phone-notices] [data-state=#{state}]"

  def browser_answers(answer)
    page.execute_script(format(SUBSCRIBE, p256dh: P256DH, auth: AUTH, answer: answer))
  end

  test "turning on registers the worker, asks the browser and keeps the device" do
    visit account_path(locale: :pt)
    assert_selector card("off")
    assert_no_selector card("on")
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    browser_answers("granted")
    within(card("off")) { click_button "Ligar" }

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
    assert_selector "[data-account-phone-notices]"
  end

  test "a refused question leaves it off and stores nothing" do
    visit account_path
    assert_selector card("off")
    browser_answers("denied")
    within(card("off")) { click_button "Turn on" }
    assert_button "Turn on", disabled: false
    assert_empty @user.push_subscriptions
  end

  test "an iPhone in a browser tab is told to add the site to the Home Screen, with no button" do
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: IPHONE)
    visit account_path
    assert_selector card("install"), text: "Add to Home Screen"
    assert_no_button "Turn on"
  ensure
    page.driver.browser.execute_cdp("Emulation.setUserAgentOverride", userAgent: "")
  end
end
