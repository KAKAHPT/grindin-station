# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-21: Sign in and the pages like it (Sign up, Forgot password, the new password, Resend the
# confirmation e-mail) were still the old light grey card with almost white fields. They wear the Account page's
# glass: a dark glass card with a hairline, dark glass fields with white letters, the provider buttons glass with
# Google's and Discord's marks before the words; the main button stays white.
class AuthGlassTest < ApplicationSystemTestCase
  GLASS = "rgba(30, 34, 39, 0.82)"
  FIELD = "rgba(255, 255, 255, 0.06)"
  WHITE = "rgb(255, 255, 255)"
  LOOK = <<~JS
    (() => { const s = (css) => getComputedStyle(document.querySelector(css));
             return { card: s("[data-auth-card]").backgroundColor, field: s("[data-auth-card] .field-input").backgroundColor,
                      letters: s("[data-auth-card] .field-input").color, label: s("[data-auth-card] label").color }; })()
  JS

  setup do
    @saved = ENV.to_h.slice(*KEYS)
    KEYS.each { |key| ENV[key] = "x" }
  end

  teardown { KEYS.each { |key| ENV[key] = @saved[key] } }

  KEYS = %w[GOOGLE_CLIENT_ID GOOGLE_CLIENT_SECRET DISCORD_CLIENT_ID DISCORD_CLIENT_SECRET].freeze

  test "every sign-in page is the dark glass card with dark glass fields" do
    use_phone_viewport
    [new_session_path, new_registration_path, new_password_path, new_confirmation_path].each do |path|
      visit path
      assert_selector "[data-auth-card] .field-input"
      assert_equal({ "card" => GLASS, "field" => FIELD, "letters" => WHITE, "label" => WHITE },
                   page.evaluate_script(LOOK), path)
    end
  end

  test "Continue with Google and with Discord are glass buttons with their marks before the words" do
    visit new_session_path
    { "google-g" => I18n.t("auth.continue_with_google"),
      "discord" => I18n.t("auth.continue_with_discord") }.each do |mark, words|
      button = find("[data-oauth] button", text: words)
      button.assert_selector "svg use[href$='##{mark}']", visible: :all
      assert_equal [FIELD, WHITE],
                   button.evaluate_script("[getComputedStyle(this).backgroundColor, getComputedStyle(this).color]")
    end
  end
end
