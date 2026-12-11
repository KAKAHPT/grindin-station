# frozen_string_literal: true

require "test_helper"

# cedhpt.com link (owner, 2026-12-11): confirm, claim once, read with the token.
class CedhptLinkTest < ActiveSupport::TestCase
  NONCE = "a" * 64

  setup { @user = users(:player_one) }

  test "confirm keeps only the nonce's digest and replaces an older link of the account" do
    first = CedhptLink.confirm!(user: @user, nonce: "b" * 64, name: "Old")
    link = CedhptLink.confirm!(user: @user, nonce: NONCE, name: "  Bruno   Jacinto  ")

    assert_not CedhptLink.exists?(first.id)
    assert_equal CedhptLink.digest(NONCE), link.nonce_digest
    assert_equal "Bruno Jacinto", link.cedhpt_name
    assert_not link.claimed?
  end

  test "a nonce must be 64 hex characters" do
    assert_raises(ArgumentError) { CedhptLink.confirm!(user: @user, nonce: "short", name: "x") }
    assert_nil CedhptLink.claim!("not-hex" * 10)
    assert_nil CedhptLink.for_token(nil)
  end

  test "claim gives a token once, forgets the nonce and finds the link by that token" do
    CedhptLink.confirm!(user: @user, nonce: NONCE, name: "Bruno")
    link, token = CedhptLink.claim!(NONCE)

    assert_match CedhptLink::SECRET, token
    assert_nil link.reload.nonce_digest
    assert link.claimed?
    assert_equal link, CedhptLink.for_token(token)
    assert_nil CedhptLink.claim!(NONCE), "a nonce is claimed only once"
    assert_nil CedhptLink.for_token("c" * 64)
  end

  test "a confirmation older than ten minutes can not be claimed" do
    CedhptLink.confirm!(user: @user, nonce: NONCE, name: "Bruno")
    travel 11.minutes do
      assert_nil CedhptLink.claim!(NONCE)
    end
  end

  test "deleting the account ends the link" do
    CedhptLink.confirm!(user: @user, nonce: NONCE, name: "Bruno")
    Accounts::Anonymize.call(user: @user)

    assert_not CedhptLink.exists?(user_id: @user.id)
  end
end
