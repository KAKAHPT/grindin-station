# frozen_string_literal: true

require "test_helper"

# The player's own pages say each thing once, and only what is true today.
class PlayerTextsTest < ActionDispatch::IntegrationTest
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

  test "Linked sign-ins says none is linked only when there is no button to link one" do
    get account_path
    assert_select "[data-account] .form-help", text: "No Google account linked."

    ENV["GOOGLE_CLIENT_ID"] = "id"
    get account_path
    assert_select "form[action='/auth/google_oauth2'] button", text: "Link Google"
    assert_select "[data-account] .form-help", text: /No Google/, count: 0
  end

  test "the Discord card has one line over its button, and the note about the name in standings" do
    ENV["DISCORD_CLIENT_ID"] = "id"
    get account_path
    assert_select "[data-account-discord] .form-help", 2
    assert_select "[data-account-discord] .form-help", text: "To play leagues on Discord."

    @user.identities.create!(provider: "discord", uid: "d-1", name: "kakahpt")
    get account_path
    assert_select "[data-account-discord] [data-discord-disconnect]", 1
    assert_select "[data-account-discord] .form-help", 1
    assert_select "[data-account-discord] [data-discord-names-hint]", 1
  end

  test "a linked cedhpt.com profile says so once" do
    nonce = "a" * 64
    CedhptLink.confirm!(user: @user, nonce: nonce, name: "Kaka")
    CedhptLink.claim!(nonce)
    get account_path
    assert_select "[data-account-cedhpt] span", text: "Linked to cedhpt.com"
    assert_select "[data-account-cedhpt] .form-help", 0
  end

  test "on the account a field has a line of help only for what its name does not say" do
    %w[en pt es].each do |locale|
      get account_path(locale: locale)
      assert_select "[data-share-decklists] .form-help", 0
      assert_select ".switch-row .form-help", 0
      assert_select "[data-account] .form-help" do |helps|
        helps.each { |help| assert_operator help.text.split.size, :<=, 15, "#{locale}: #{help.text}" }
      end
    end
  end
end
