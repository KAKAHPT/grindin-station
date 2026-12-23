# frozen_string_literal: true

require "application_system_test_case"

# Players who had an account saw only Sign up at the top (owner, 2026-12-23): a cookie told new browsers apart, and a
# new address, another browser or an app's own browser had none. The top bar now always reads Sign in; whoever has no
# account finds Google, Discord and Sign up in its form.
class SignInAlwaysVisibleTest < ApplicationSystemTestCase
  test "a visitor sees Sign in alone, whole, on every screen, and its form leads to Create account" do
    [[360, "es"], [390, "pt"], [768, "es"], [1440, "en"]].each do |width, locale|
      use_phone_viewport(width: width, height: 800)
      visit events_path(locale: locale)
      assert_selector "[data-topbar] a[data-topbar-sign-in]", text: I18n.t("topbar.sign_in", locale: locale), count: 1
      assert_no_selector "[data-topbar] a", text: I18n.t("topbar.sign_up", locale: locale)
      link = find("a[data-topbar-sign-in]").evaluate_script("this.getBoundingClientRect().toJSON()")
      assert_operator link["right"], :<=, width, "#{width} #{locale}"
      assert_operator link["height"], :<=, 44, "#{width} #{locale}: one line"

      find("a[data-topbar-sign-in]").click
      assert_selector "#login-form"
      find("[data-sign-up-copy] a.btn").click
      assert_field "user[password_confirmation]"
    end
  end

  test "a page the browser kept from before signing in is asked for again when one goes back to it" do
    visit events_path
    come_back
    assert(wait_until { page.evaluate_script("window.kept") != true }, "the page was not loaded again")

    sign_in_as(users(:player_one))
    visit events_path
    come_back
    assert_selector "[data-user-menu]"
    assert_equal true, page.evaluate_script("window.kept")
  end

  private

  def come_back
    page.execute_script("window.kept = true; dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))")
  end

  def wait_until(limit = 4)
    stop = Process.clock_gettime(Process::CLOCK_MONOTONIC) + limit
    until (done = yield)
      return false if Process.clock_gettime(Process::CLOCK_MONOTONIC) > stop

      sleep 0.05
    end
    done
  end
end
