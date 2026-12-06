# frozen_string_literal: true

require "test_helper"

class PasswordsControllerTest < ActionDispatch::IntegrationTest
  # Owner, 2026-12-06: locked out of the test site, which sends no mail. There the reset opens at once.
  test "on the test site a reset request opens the new password page, since no mail is sent" do
    on_staging do
      assert_no_enqueued_emails do
        post passwords_path, params: { email_address: users(:player_one).email_address }
      end
      assert_match %r{/passwords/[^/]+/edit\z}, response.location
      assert_equal I18n.t("flash.notice.staging_password_reset"), flash[:notice]
      follow_redirect!
      assert_response :success

      post passwords_path, params: { email_address: "nobody@example.com" }
      assert_redirected_to new_password_path
      assert_equal I18n.t("flash.alert.staging_no_account"), flash[:alert]
    end
  end

  test "the real site never opens a reset without the mail" do
    assert_enqueued_emails 1 do
      post passwords_path, params: { email_address: users(:player_one).email_address }
    end
    assert_redirected_to new_session_path
  end

  test "the test site says on the forgot page that no mail is sent" do
    get new_password_path
    assert_select "[data-staging-reset]", 0

    on_staging do
      get new_password_path
      assert_select "[data-staging-reset]", text: I18n.t("auth.forgot_help_staging")
    end
  end

  test "a reset marks the password as set for an OAuth-created user" do
    user = users(:player_one)
    user.update!(password_set: false)

    put password_path(user.password_reset_token),
        params: { password: "new-pass-123", password_confirmation: "new-pass-123" }

    assert_redirected_to new_session_path
    assert user.reload.password_set
    assert user.authenticate("new-pass-123")
  end

  test "a reset confirms an unconfirmed sign-up, since the mail proved the mailbox" do
    user = users(:player_one)
    user.update_column(:confirmed_at, nil) # rubocop:disable Rails/SkipsModelValidations

    put password_path(user.password_reset_token),
        params: { password: "new-pass-123", password_confirmation: "new-pass-123" }

    assert user.reload.confirmed?
  end

  test "a reset also unlinks the Google/Discord sign-ins, which could be someone else's" do
    user = users(:player_one)
    user.identities.create!(provider: "google_oauth2", uid: "g-1", name: "p1")

    put password_path(user.password_reset_token),
        params: { password: "new-pass-123", password_confirmation: "new-pass-123" }

    assert_redirected_to new_session_path
    assert_empty user.reload.identities
  end

  test "a mismatched confirmation changes nothing" do
    user = users(:player_one)
    user.update!(password_set: false)

    put password_path(user.password_reset_token),
        params: { password: "new-pass-123", password_confirmation: "other-123" }

    assert_response :redirect
    assert_match %r{/passwords/[^/]+/edit\z}, response.location
    assert_not user.reload.password_set
  end

  test "a blank or short password is rejected and keeps the sessions" do
    user = users(:player_one)
    user.update!(password_set: false)
    user.sessions.create!(user_agent: "other device")

    ["", "short"].each do |password|
      put password_path(user.password_reset_token), params: { password: password, password_confirmation: password }

      assert_match %r{/passwords/[^/]+/edit\z}, response.location
      assert_equal I18n.t("flash.alert.password_too_short"), flash[:alert]
    end
    user.reload
    assert_not user.password_set
    assert user.authenticate("password123")
    assert_predicate user.sessions, :exists?
  end

  test "an invalid token goes back to the reset request" do
    get edit_password_path("not-a-token")

    assert_redirected_to new_password_path
  end

  private

  # The test site's switch, with its entry password given once (the gate then remembers this browser).
  def on_staging
    previous = %w[GS_STAGING STAGING_PASSWORD].index_with { |key| ENV.fetch(key, nil) }
    ENV["GS_STAGING"] = "1"
    ENV["STAGING_PASSWORD"] = "a-long-entry-password"
    https! # the gate's pass cookie is for https only
    get new_password_path, headers: { "HTTP_AUTHORIZATION" => ActionController::HttpAuthentication::Basic
      .encode_credentials(Staging::USER, ENV.fetch("STAGING_PASSWORD")) }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
    https!(false)
  end
end
