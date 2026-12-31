# frozen_string_literal: true

require "test_helper"

# The account is a menu with one page per subject: each has its own fields and its own button, a save comes back to
# the page it was made on, and what leads to a subject opens it.
class AccountSectionsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one test per page
  include PushDevices

  FIELDS = { nil => "user[name]", "visibility" => "user[visibility]", "password" => "user[password]",
             "phone" => "phone_notices", "team" => "team[name]", "delete" => "confirmation" }.freeze

  setup do
    ENV["VAPID_PRIVATE_KEY"] = VAPID
    @user = users(:player_one)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  teardown { ENV.delete("VAPID_PRIVATE_KEY") }

  test "each page has its own subject and no other, and the menu marks it" do
    FIELDS.each do |section, field|
      get account_path(section: section)
      FIELDS.each_value { |name| assert_select "[name='#{name}']", (name == field ? 1 : 0), "#{section}: #{name}" }
      assert_select "[data-account-menu] a", 8
      assert_select "[data-account-menu] a[aria-current=page][href=?]", account_path(section: section)
      assert_select ".ac-page > h1", 1
    end
  end

  test "the menu in the three languages" do
    { en: ["Edit profile", "Linked accounts"], pt: ["Editar perfil", "Contas ligadas"],
      es: ["Editar perfil", "Cuentas vinculadas"] }.each do |locale, (first, third)|
      get account_path(locale: locale)
      assert_equal [first, third], css_select("[data-account-menu] a").map(&:text).values_at(0, 2)
      assert_no_match(/translation missing/i, response.body)
    end
  end

  test "a page that is not there, or of a paused module, is Edit profile" do
    ENV.delete("VAPID_PRIVATE_KEY")
    Features.settings = Features.settings.merge(teams: false, judges: false)
    %w[phone team judge nothing].each do |section|
      get account_path(section: section)
      assert_response :success
      assert_select "[name='user[name]']", 1
      assert_select "[data-account-menu] a", 5
    end
    get account_path(section: { a: 1 })
    assert_response :success
  ensure
    Features.settings = nil
  end

  test "a save comes back to its page and changes nothing of the others" do
    @user.update!(bio: "Kept", visibility: "public")
    patch account_path(section: "visibility"), params: { user: { visibility: "private", show_results: "0" } }
    assert_redirected_to account_path(section: "visibility")
    assert_equal ["Kept", "private", false], @user.reload.values_at(:bio, :visibility, :show_results)

    patch account_path(section: "password"),
          params: { user: { password: "newpassword1", password_confirmation: "newpassword1",
                            current_password: "password123" } }
    assert_redirected_to account_path(section: "password")

    delete account_path, params: { confirmation: "nope" }
    assert_redirected_to account_path(section: "delete")
  end

  test "messages and invitations from organizers are a switch of Visibility, on until turned off" do
    get account_path(section: "visibility")
    assert_select "label.switch-row", text: /Messages and invitations from organizers whose tournaments I played/ do
      assert_select "input.switch[name='user[organizer_messages]'][checked]", 1
    end
    patch account_path(section: "visibility"), params: { user: { organizer_messages: "0" } }
    assert_redirected_to account_path(section: "visibility")
    assert_not @user.reload.organizer_messages?
    get account_path(section: "visibility")
    assert_select "input.switch[name='user[organizer_messages]']:not([checked])", 1
  end

  test "the switch is not there while Community is off" do
    Features.settings = Features.settings.merge(community: false)
    get account_path(section: "visibility")
    assert_select "[name='user[organizer_messages]']", 0
  ensure
    Features.settings = nil
  end

  test "a refusal is drawn on the page it was made on, beside its button" do
    patch account_path(section: "password"),
          params: { user: { password: "newpassword1", password_confirmation: "other",
                            current_password: "password123" } }
    assert_response :unprocessable_content
    assert_select "[name='user[password]']", 1
    assert_select "[name='user[name]']", 0
    assert_select "form [data-account-save] [role=alert] li", 1
  end

  test "a new e-mail with the wrong password keeps what was typed and says no link was sent" do
    patch account_path, params: { user: { name: "Typed", bio: "Typed too", email_address: "next@example.com",
                                          current_password: "wrong" } }
    assert_response :unprocessable_content
    assert_select "[name='user[name]'][value=Typed]"
    assert_select "[name='user[bio]']", text: "Typed too"
    assert_select "[name='user[email_address]'][value='next@example.com']"
    assert_select "[data-pending-email]", 0
    assert_select "[data-email-change-target=password]:not([hidden])"

    patch account_path, params: { user: { handle: "é!", email_address: "next@example.com",
                                          current_password: "password123" } }
    assert_response :unprocessable_content
    assert_select "[data-pending-email]", 0
    assert_equal "player1@example.com", @user.reload.email_address
    assert_nil @user.unconfirmed_email
  end

  test "the current password is asked for only by a new e-mail" do
    get account_path
    assert_select "[data-email-change-target=password][hidden] [name='user[current_password]']"
    @user.update!(password_set: false)
    get account_path
    assert_select "[name='user[current_password]']", 0
    get account_path(section: "password")
    assert_select "[name='user[current_password]']", 0
    assert_select "[data-account-save] button", text: "Set password"
  end

  test "a new password that cancels a waiting e-mail change says so" do
    @user.update!(unconfirmed_email: "next@example.com")
    patch account_path(section: "password"),
          params: { user: { password: "newpassword1", password_confirmation: "newpassword1",
                            current_password: "password123" } }
    assert_nil @user.reload.unconfirmed_email
    follow_redirect!
    assert_select "[data-flash=notice]", text: /The change to next@example.com was cancelled/
  end

  test "a refusal names the field as the page does" do
    patch account_path, params: { user: { bio: "a" * 501 } }
    assert_select "label", text: "About you"
    assert_select "[data-account-save] [role=alert] li", text: /\AAbout you is too long/
  end

  test "what leads to a subject opens its page" do
    get notifications_path
    assert_select "a[data-phone-notices-link], [data-phone-notices-link] a" do |links|
      assert_equal account_path(section: "phone"), links.first["href"]
    end
    get new_judge_request_path
    assert_select "a[href=?]", account_path(section: "judge")
    post teams_path, params: { team: { name: "Porto Grinders" } }
    assert_redirected_to account_path(section: "team")
  end
end
