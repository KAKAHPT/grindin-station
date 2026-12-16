# frozen_string_literal: true

require "application_system_test_case"

# Owner, 2026-12-15 (full check, point A): with every module on, the top bar's links broke onto two lines on
# tablets and small computers and ran under Sign up and the viewer's picture. Signed in, in Portuguese, the bar
# needs about 1270 px, so below 1280 px the links live in the menu button's drawer, as on a phone. With Euro and Road
# to Euro both on, their entry is a button (its label "Euro"), counted with the links.
class TopbarTabletMenuTest < ApplicationSystemTestCase
  LOCALES = %w[en pt es].freeze

  BAR = <<~JS
    (() => {
      const burger = document.querySelector(".topbar-burger");
      const links = [...document.querySelectorAll(".topbar-links a, .topbar-links .topbar-group-label")].filter((a) => a.getClientRects().length && getComputedStyle(document.querySelector(".topbar-panel")).visibility !== "hidden");
      const end = document.querySelector(".topbar-end").getBoundingClientRect();
      const tops = new Set(links.map((a) => Math.round(a.getBoundingClientRect().top)));
      const under = links.filter((a) => { const r = a.getBoundingClientRect(); return r.right > end.left && r.left < end.right; });
      return { burger: getComputedStyle(burger).display !== "none", shown: links.length,
               rows: tops.size, tall: links.filter((a) => a.getBoundingClientRect().height > 30).length,
               under: under.length, overflow: document.documentElement.scrollWidth - document.documentElement.clientWidth };
    })()
  JS

  setup do
    @user = User.create!(name: "Tablet Reader", email_address: "tab-#{SecureRandom.hex(3)}@example.com",
                         password: "password123", handle: "tablet-reader")
  end

  def at(width)
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: 900, deviceScaleFactor: 1, mobile: false)
  end

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "below 1280 px the links are in the menu button's drawer, signed in or not" do
    [768, 1024, 1180, 1279].each do |width|
      at(width)
      visit root_path(locale: "pt")
      bar = page.evaluate_script(BAR)
      assert bar["burger"], "no menu button at #{width} px"
      assert_equal 0, bar["shown"], "links in the bar at #{width} px"
      assert_operator bar["overflow"], :<=, 0, "the page scrolls sideways at #{width} px"
    end

    visit root_path(locale: "en")
    sign_in_as(@user)
    at(1024)
    visit root_path(locale: "pt")
    find(".topbar-burger").click
    assert_selector ".topbar-links a", text: I18n.t("topbar.my_events", locale: :pt), visible: :visible
    assert_selector ".topbar-links a", text: I18n.t("topbar.feed", locale: :pt), visible: :visible
  end

  test "from 1280 px every link sits on one row, clear of the picture and the bell, in every language" do
    sign_in_as(@user)
    [1280, 1440].each do |width|
      at(width)
      LOCALES.each do |locale|
        visit root_path(locale: locale)
        bar = page.evaluate_script(BAR)
        assert_not bar["burger"], "a menu button at #{width} px (#{locale})"
        assert_operator bar["shown"], :>=, 9, "links missing at #{width} px (#{locale})"
        assert_equal 1, bar["rows"], "links on two rows at #{width} px (#{locale})"
        assert_equal 0, bar["tall"], "a link broken in two lines at #{width} px (#{locale})"
        assert_equal 0, bar["under"], "a link under the picture or the bell at #{width} px (#{locale})"
      end
    end
  end
end
