# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-24: two fields need no word Required, and a new account is explained once, over Sign up. Someone who
# forgot the password has an account: nothing there offers a new one.
class AuthPagesTextsTest < ActionDispatch::IntegrationTest
  test "sign in and sign up say each thing once" do
    ENV["GOOGLE_CLIENT_ID"] = "id"
    get new_session_path
    assert_select "[data-auth-card] input[required]", 2
    assert_select "[data-auth-card] label", text: /required/i, count: 0
    assert_select "[data-auth-card]", text: /New here/, count: 0
    assert_select "[data-sign-up-copy]", text: /No account yet\?/

    get new_registration_path
    assert_select "[data-auth-card] .auth-foot", text: "Already have an account? Sign in"
  ensure
    ENV.delete("GOOGLE_CLIENT_ID")
  end

  test "forgot, new password and resend are the field and the button, with the way back" do
    { new_password_path => "Send reset link", new_confirmation_path => "Resend",
      edit_password_path(users(:player_one).password_reset_token) => "Save password" }.each do |path, button|
      get path
      submits = css_select("[data-auth-card] form button, [data-auth-card] form input[type=submit]")
      assert_equal([button], submits.map { |submit| submit["value"].presence || submit.text.squish })
      assert_select "[data-auth-card] .auth-foot, [data-auth-card] form p", count: 0
      assert_select "[data-auth-card] a[href=?]", new_session_path, count: 1
    end
  end
end
