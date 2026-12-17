# frozen_string_literal: true

require "test_helper"

# An online league (owner, 2026-12-17): played over a webcam; players register on the site, in the league's Discord
# server (its invite on the league page) or another way the description tells.
class LeagueOnlineTest < ActiveSupport::TestCase
  INVITE = "https://discord.gg/liga-online"

  setup { @league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer)) }

  test "a league is played in person unless marked online" do
    assert_not_predicate League.new, :online?
    assert_predicate @league, :registers_on_site?
  end

  test "an online league may send players to another way, told in the description" do
    @league.update!(online: true, registration_mode: "other", description: "Sign up in our form.")

    assert_not_predicate @league, :registers_on_site?
  end

  test "an online league registering in Discord needs the server's invite, a real Discord invite" do
    Features.switch!(:discord, false)
    @league.assign_attributes(online: true, registration_mode: "discord")
    assert_not @league.valid?
    assert @league.errors.added?(:discord_invite_url, :blank)

    @league.discord_invite_url = "https://example.com/discord"
    assert_not @league.valid?
    assert @league.errors.added?(:discord_invite_url, :invalid, value: "https://example.com/discord")

    @league.discord_invite_url = "  #{INVITE}  "
    @league.save!
    assert_equal INVITE, @league.reload.discord_invite_url
    assert_not_predicate @league, :registers_on_site?
  end

  test "a league played in person registers on the site: another way and Discord without the bot fall back" do
    Features.switch!(:discord, false)
    @league.update!(registration_mode: "other")
    assert_equal "site", @league.registration_mode

    @league.update!(registration_mode: "discord")
    assert_equal "site", @league.reload.registration_mode
  end

  test "with the Discord bot a league played in person still registers through it" do
    @league.update!(registration_mode: "discord")

    assert_equal "discord", @league.reload.registration_mode
  end

  test "registering another way needs a description that says how" do
    @league.assign_attributes(online: true, registration_mode: "other", description: "")
    assert_not @league.valid?
    assert_includes @league.errors[:description], I18n.t("activerecord.errors.messages.says_how_to_register")

    @league.description = "Sign up in our form."
    assert_predicate @league, :valid?
  end

  test "unticking online keeps no invite and brings Register back" do
    @league.update!(online: true, registration_mode: "other", description: "Form", discord_invite_url: INVITE)
    @league.update!(online: false)

    assert_equal ["site", nil], [@league.registration_mode, @league.discord_invite_url]
  end

  test "only site, discord and other are ways to register" do
    @league.assign_attributes(online: true, registration_mode: "elsewhere")

    assert_not @league.valid?
  end
end
