# frozen_string_literal: true

require "test_helper"

# The account's own Discord card (owner, 2026-12-14, like TopDeck's Social links): the one place where a player
# links Discord for the leagues' bot, on the existing Discord sign-in. Discord is never listed twice.
class AccountsDiscordLinkTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:player_one)
    post session_path, params: { session: { email_address: @user.email_address, password: "password123" } }
  end

  test "not connected: Not connected and Connect Discord on the existing sign-in" do
    discord_on { get account_path }

    assert_select "section[data-account-discord]" do
      assert_select "[data-discord-state]", text: "Not connected"
      assert_select "form[action='/auth/discord'][method=post][data-link-discord] button", text: "Connect Discord"
      assert_select "[data-discord-linked]", count: 0
    end
  end

  test "connected: Connected as the Discord name, and Disconnect deletes the identity" do
    identity = @user.identities.create!(provider: "discord", uid: "d-1", name: "kakahpt")
    @user.identities.create!(provider: "google_oauth2", uid: "g-1", email: "p1@gmail.example")

    discord_on { get account_path }

    assert_select "section[data-account-discord]" do
      assert_select "[data-discord-linked]", text: /Connected:\s*kakahpt/
      assert_select "form[action=?] button[data-discord-disconnect]", unlink_identity_path(identity)
      assert_select "[data-link-discord]", count: 0
    end
    # Linked sign-ins lists Google only: Discord has its own card.
    assert_select "[data-account-identities] li", count: 1
    assert_select "[data-account-identities] li", text: /Google/
  end

  test "Discord as the only way to sign in: no Disconnect, the line to set a password first" do
    @user.update!(password_set: false)
    @user.identities.create!(provider: "discord", uid: "d-1", name: "kakahpt")

    discord_on { get account_path }

    assert_select "section[data-account-discord]" do
      assert_select "[data-discord-linked]"
      assert_select "[data-discord-disconnect]", count: 0
      assert_select "[data-discord-only-sign-in]"
    end
    assert_select "[data-account-identities] li", count: 0
  end

  test "with the module off the card is not there and Discord stays in Linked sign-ins" do
    @user.identities.create!(provider: "discord", uid: "d-1", name: "kakahpt")
    Features.settings = Features.settings.merge(discord: false)

    discord_on { get account_path }

    assert_select "section[data-account-discord]", count: 0
    assert_select "[data-account-identities] li", text: /Discord/
  ensure
    Features.settings = nil
  end

  test "linking Discord from the account confirms under the bell with the Discord name" do
    OmniAuth.config.test_mode = true
    OmniAuth.config.mock_auth[:discord] = OmniAuth::AuthHash.new(
      provider: "discord", uid: "d-9", info: { name: "kakahpt", email: "x@discord.example" },
      extra: { raw_info: { verified: true } }
    )

    discord_on { get "/auth/discord/callback" }

    assert_redirected_to account_path
    assert_equal "Discord connected as kakahpt.", flash[:bell_notice]
  ensure
    OmniAuth.config.mock_auth[:discord] = nil
    OmniAuth.config.test_mode = false
  end

  private

  def discord_on(&block)
    with_env("DISCORD_CLIENT_ID" => "id", "DISCORD_CLIENT_SECRET" => "secret", &block)
  end
end
