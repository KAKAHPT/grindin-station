# frozen_string_literal: true

require "test_helper"

# Moxfield, X, YouTube and Instagram: written on the account, shown under the name on the public profile.
class ProfileLinksPagesTest < ActionDispatch::IntegrationTest
  setup do
    @user = User.create!(name: "Rita Grind", email_address: "rita@example.test", password: "password123",
                         handle: "rita")
  end

  test "the account asks for each one under About you, and saves names and links alike" do
    sign_in(@user)
    get account_path
    assert_select "form[data-account-form]" do
      ProfileLinks::NETWORKS.each_key { |key| assert_select "input[name='user[links][#{key}]']", 1 }
    end

    patch account_path, params: { user: { links: { moxfield: "rita", x: "https://twitter.com/rita", youtube: "",
                                                   instagram: "" } } }

    assert_redirected_to account_path
    assert_equal({ "moxfield" => "https://moxfield.com/users/rita", "x" => "https://x.com/rita" }, @user.reload.links)
    get account_path
    assert_select "input[name='user[links][moxfield]'][value='https://moxfield.com/users/rita']"
  end

  test "a wrong one is refused in words, with what was typed still there" do
    sign_in(@user)
    patch account_path, params: { user: { links: { moxfield: "https://example.com/rita" } } }

    assert_response :unprocessable_content
    assert_select "[data-account-save] [role=alert] li", text: /Moxfield/
    assert_select "input[name='user[links][moxfield]'][value='https://example.com/rita']"
    assert_empty @user.reload.links
  end

  test "saving another part of the account keeps the links, and empty fields take them away" do
    @user.update!(links: { "moxfield" => "rita" })
    sign_in(@user)
    patch account_path, params: { user: { bio: "Lisboa" } }
    assert_equal ["moxfield"], @user.reload.links.keys

    patch account_path, params: { user: { links: { moxfield: "" } } }
    assert_empty @user.reload.links
  end

  test "the profile shows them under the name: Moxfield in words, the others by their symbol and a name to hear" do
    @user.update!(links: { "instagram" => "rita", "moxfield" => "rita", "x" => "rita" })

    get profile_path("rita")

    assert_select ".pp-id [data-profile-links] a", 3
    assert_equal %w[moxfield x instagram], css_select("[data-profile-link]").pluck("data-profile-link")
    assert_select "a[data-profile-link=moxfield][href='https://moxfield.com/users/rita'][target=_blank]",
                  text: "Moxfield"
    assert_select "a[data-profile-link=x][aria-label=X][rel~=noopener][rel~=nofollow] svg", 1
  end

  test "without links there is nothing, and a private profile shows none" do
    get profile_path("rita")
    assert_response :success
    assert_select "[data-profile-links]", 0

    @user.update!(links: { "moxfield" => "rita" }, visibility: "private")
    get profile_path("rita")
    assert_response :not_found
    assert_select "[data-profile-links]", 0
  end

  test "deleting the account takes them away" do
    @user.update!(links: { "moxfield" => "rita" })
    Accounts::Anonymize.call(user: @user)

    assert_empty @user.reload.links
  end

  test "the privacy page says they are kept and that they go with the account" do
    %w[en pt es].each do |locale|
      get privacy_path(locale: locale)
      assert_select "main", text: /Moxfield, X, YouTube.{1,5}Instagram/, count: 1
    end
  end

  private

  def sign_in(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
