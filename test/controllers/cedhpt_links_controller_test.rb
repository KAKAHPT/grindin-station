# frozen_string_literal: true

require "test_helper"

# cedhpt.com link, the player's side (2026-12-11): confirm page, Link, Cancel, unlink from the account.
class CedhptLinksControllerTest < ActionDispatch::IntegrationTest
  NONCE = "d" * 64

  setup { @user = users(:player_one) }

  test "signed out is sent to sign in and comes back to the confirm page" do
    get cedhpt_link_path(nonce: NONCE, name: "Bruno")

    assert_redirected_to new_session_path
    assert_equal cedhpt_link_url(nonce: NONCE, name: "Bruno"), session[:return_to_after_authenticating]
  end

  test "the confirm page names the cedhpt.com player and the signed-in account, and says what is shared" do
    sign_in @user
    get cedhpt_link_path(nonce: NONCE, name: "<b>Bruno</b>")

    assert_response :success
    assert_select "[data-cedhpt-link] strong", text: "<b>Bruno</b>"
    assert_select "[data-cedhpt-link] strong", text: @user.name
    assert_select "[data-cedhpt-shares] li", 3
    assert_select "input[name=nonce][value=?]", NONCE
    assert_select "a[data-cedhpt-cancel][href=?]",
                  "#{CedhptLinksController::RETURN_URL}?action=callback&cancelled=1"
  end

  test "a bad nonce shows no Link button" do
    sign_in @user
    get cedhpt_link_path(nonce: "nope")

    assert_response :unprocessable_content
    assert_select "[data-cedhpt-invalid]"
    assert_select "[data-cedhpt-confirm]", 0
  end

  test "Link confirms, audits and goes back to cedhpt.com's fixed address with the nonce" do
    sign_in @user

    assert_difference -> { CedhptLink.count }, 1 do
      post cedhpt_link_path, params: { nonce: NONCE, name: "Bruno", return: "https://evil.example" }
    end
    assert_redirected_to "#{CedhptLinksController::RETURN_URL}?action=callback&nonce=#{NONCE}"
    link = @user.reload.cedhpt_link
    assert_equal "Bruno", link.cedhpt_name
    assert AuditEvent.exists?(action: "cedhpt_linked", subject_id: link.id)
  end

  test "Link with a bad nonce links nothing" do
    sign_in @user

    assert_no_difference -> { CedhptLink.count } do
      post cedhpt_link_path, params: { nonce: "x" }
    end
    assert_redirected_to account_path(section: "links")
  end

  test "the account shows a claimed link and unlinks it" do
    CedhptLink.confirm!(user: @user, nonce: NONCE, name: "Bruno Jacinto")
    CedhptLink.claim!(NONCE)
    sign_in @user
    get account_path(section: "links")

    assert_select "[data-account-cedhpt]", text: /Bruno Jacinto/
    assert_select "[data-account-cedhpt] form[action=?]", account_cedhpt_link_path

    delete account_cedhpt_link_path
    assert_redirected_to account_path(section: "links")
    assert_nil @user.reload.cedhpt_link
    assert AuditEvent.exists?(action: "cedhpt_unlinked", subject_id: @user.id)
  end

  test "without a link the account points to cedhpt.com" do
    sign_in @user
    get account_path(section: "links")

    assert_select "[data-account-cedhpt] a[href=?]", "https://cedhpt.com/profile/"
    assert_select "[data-account-cedhpt] form", 0
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
