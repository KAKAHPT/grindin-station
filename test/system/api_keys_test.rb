# frozen_string_literal: true

require "application_system_test_case"

# Making a key in the browser: a window shows it once; and the box's code follows what is picked.
class ApiKeysSystemTest < ApplicationSystemTestCase
  include FeedTournament

  setup do
    @organizer = event_organizers(:standard_organizer)
    @organizer.user.update!(handle: "coimbra-cup", password: "password123")
  end

  test "an admin makes a key: the window shows it, closing it takes it off the page" do
    users(:admin_user).update!(password: "password123")
    enter(users(:admin_user))
    visit admin_api_keys_path
    fill_in "api_key[name]", with: "Internal test"
    click_on "Create key"

    assert_selector "dialog[open][data-api-key-made]", text: "Key for Internal test"
    token = find("dialog code").text

    assert_equal "Internal test", ApiKey.for(token)&.name
    assert_selector "[data-api-key]", text: "Internal test"
    assert_predicate find_field("api_key[name]", visible: :all).value, :blank?
    find("dialog").send_keys(:escape)

    assert_no_selector "dialog[data-api-key-made]", visible: :all
    assert_not_includes page.html, token
    click_on "Modules"

    assert_current_path admin_modules_path
    page.go_back

    assert_selector "[data-api-keys]"
    assert_not_includes page.html, token
  end

  test "an organizer makes the key, then changes it, asked first" do
    ApiKey.give!(@organizer, by: users(:admin_user))
    enter(@organizer.user)
    visit organizer_api_path
    click_on "Create key"
    first = find("dialog[open] code").text
    click_on "Close"

    assert_selector "[data-api-key-state=key]", text: "ends in #{first.last(4)}"
    accept_confirm { click_on "Change key" }
    second = find("dialog[open] code").text

    assert_not_equal first, second
    assert_nil ApiKey.for(first)
    assert ApiKey.for(second)
  end

  test "the box's code follows the select, and what was typed under it stays" do
    build_feed_tournament
    SiteSetting.set(ApiKeys::Request::SWITCH, true)
    enter(@organizer.user)
    visit organizer_api_path
    fill_in "text", with: "Our tournaments"
    select @t.name, from: "box"

    assert_selector "[data-api-code]", text: "/embed/t/#{@t.slug}"
    assert_equal "Our tournaments", find_field("text").value
  end

  private

  def enter(user)
    visit new_session_path
    fill_in "session[email_address]", with: user.email_address
    fill_in "session[password]", with: "password123"
    within("form[action$=\"/session\"]") { click_on "Sign in" }
    assert_no_current_path new_session_path
  end
end
