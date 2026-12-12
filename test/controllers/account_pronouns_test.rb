# frozen_string_literal: true

require "test_helper"

# Pronouns from a fixed list (owner, 2026-12-12): shown as a small tag after the name in standings and tables.
class AccountPronounsTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:player_one)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  test "the account page offers the pronouns as a list, none by default" do
    get account_path

    assert_select "select[name='user[pronouns]'] option[value='']"
    User::PRONOUNS.each { |key| assert_select "select[name='user[pronouns]'] option[value=?]", key }
  end

  test "a player picks pronouns and can take them away" do
    patch account_path, params: { user: { pronouns: "they_them" } }

    assert_equal "they_them", @user.reload.pronouns

    patch account_path, params: { user: { pronouns: "" } }

    assert_nil @user.reload.pronouns
  end

  test "anything outside the list is refused" do
    patch account_path, params: { user: { pronouns: "xe/xem" } }

    assert_nil @user.reload.pronouns
  end

  test "the tag reads in the page's language" do
    @user.update!(pronouns: "she_her")

    assert_equal "she/her", I18n.with_locale(:en) { @user.pronoun_label }
    assert_equal "ela/dela", I18n.with_locale(:pt) { @user.pronoun_label }
    assert_nil User.new.pronoun_label
  end
end
