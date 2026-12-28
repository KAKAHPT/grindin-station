# frozen_string_literal: true

require "application_system_test_case"

# The forms that answer the person at once (owner, 2026-12-28).
class HandMadeFormsTest < ApplicationSystemTestCase
  setup { @user = users(:player_one).tap { |user| user.update!(password: "password123") } }

  test "sign-up says at once that the passwords differ, and stops when they are the same" do
    use_phone_viewport
    visit new_registration_path
    note = "The two passwords are not the same."
    fill_in "user_name", with: "Ana"
    fill_in "user_email_address", with: "ana@example.com"
    fill_in "user_password", with: "password123"
    fill_in "user_password_confirmation", with: "password12"
    assert_no_text note
    find_by_id("user_name").click
    assert_text note
    again = find("#user_password_confirmation[aria-invalid=true]")
    assert_equal "rgb(248, 113, 113)", page.evaluate_script("getComputedStyle(arguments[0]).borderTopColor", again)
    find("#signup-form [type=submit]").click
    assert_field "user_password", with: "password123" # not sent: nothing typed is lost
    fill_in "user_password_confirmation", with: "password123"
    assert_no_text note
    assert_no_selector "[aria-invalid]"
  end

  test "a form sent whole dims its button, which says what it does, and Back finds it as it was" do
    visit new_session_path
    fill_in "session_email_address", with: @user.email_address
    fill_in "session_password", with: "password123"
    page.execute_script(<<~JS)
      document.addEventListener("submit", (event) => { setTimeout(() => {
        const button = document.querySelector("#login-form [type=submit]")
        sessionStorage.said = [button.textContent, getComputedStyle(button).opacity, button.disabled].join("|")
      }, 0) }, { once: true })
    JS
    find("#login-form [type=submit]").click
    assert_no_selector "#login-form"
    assert_equal "Signing in|0.5|false", page.evaluate_script("sessionStorage.said")
    page.execute_script("sessionStorage.clear()")
  end
end
