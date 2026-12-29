# frozen_string_literal: true

require "test_helper"

# The player's own pages say each thing once, and only what is true today.
class PlayerTextsTest < ActionDispatch::IntegrationTest
  SECTIONS = ["visibility", "judge", "password", "links", "team", nil].freeze

  setup do
    @user = users(:player_one)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  teardown { %w[GOOGLE_CLIENT_ID DISCORD_CLIENT_ID].each { |key| ENV.delete(key) } }

  test "My events and My decks have no line under the title; the number of events stays" do
    get my_events_path
    assert_select "[data-list-header] h1", text: "My events"
    assert_select "[data-list-header] p", 0
    assert_select "[data-my-playing] h2 .me-count", 1

    get decks_path
    assert_select "[data-list-header] h1", text: "My decks"
    assert_select "[data-list-header] p", 0
  end

  test "the decks' legend explains the orange, in its colour, and empty is one sentence" do
    @user.decks.delete_all
    get decks_path
    assert_select "[data-decks-empty]", text: "No decks yet."

    @user.decks.create!(moxfield_id: "abcDEF123", name: "Kinnan", state: "ready", imported_at: Time.current)
    %w[en pt es].zip(%w[Orange Laranja Naranja]).each do |locale, word|
      get decks_path(locale: locale)
      assert_select ".deck-legend .deck-stale", text: word
      assert_select ".deck-legend .deck-fresh", 0
    end
  end

  test "Linked accounts lists only what can be linked or is linked" do
    get account_path(section: "links")
    assert_select "[data-account-identities] li", 1
    assert_select "[data-account-identities] li[data-account-cedhpt]", 1

    ENV["GOOGLE_CLIENT_ID"] = "id"
    get account_path(section: "links")
    assert_select "[data-account-identities] li:first-child", text: /Google\s+Not linked/
    assert_select "form[action='/auth/google_oauth2'] button", text: "Link"
  end

  test "Discord's line says what it is for until it is linked, and the note about the name in standings stays" do
    ENV["DISCORD_CLIENT_ID"] = "id"
    get account_path(section: "links")
    assert_select "[data-account-discord]", text: /To play leagues on Discord\./
    assert_select "[data-discord-names-hint]", 1

    @user.identities.create!(provider: "discord", uid: "d-1", name: "kakahpt")
    get account_path(section: "links")
    assert_select "[data-account-discord] [data-discord-disconnect]", 1
    assert_select "[data-account-discord]", text: /To play leagues/, count: 0
    assert_select "[data-discord-names-hint]", 1
  end

  test "a linked cedhpt.com profile says so once" do
    nonce = "a" * 64
    CedhptLink.confirm!(user: @user, nonce: nonce, name: "Kaka")
    CedhptLink.claim!(nonce)
    get account_path(section: "links")
    assert_select "[data-account-cedhpt]", text: /cedhpt\.com\s+Kaka/
    assert_select "[data-account-cedhpt]", text: /press Link/, count: 0
  end

  test "on the account a field has a line of help only for what its name does not say" do
    %w[en pt es].each do |locale|
      SECTIONS.each do |section|
        get account_path(locale: locale, section: section)
        assert_select ".switch-row .form-help", 0
        css_select("[data-account] .form-help").each do |help|
          assert_operator help.text.split.size, :<=, 15, "#{locale}: #{help.text}"
        end
      end
    end
  end
end
