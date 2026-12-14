# frozen_string_literal: true

require "test_helper"

# /link: a player at a table in play pastes the game's link (SpellTable, Convoke…); it shows on the table's Discord
# message and on the league page for the table's players.
class DiscordLinkCommandTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  URL = "https://spelltable.wizards.com/game/abc"

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    @table = LeagueBuilder.fill_table!(@league, @players.first(4)).league_table
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
  end

  test "a seated player pastes the link and it shows on the league page" do
    reply = send_link(URL, user: 2)

    assert_equal I18n.t("discord.link.saved"), reply.dig("data", "embeds", 0, "description")
    assert_equal [URL, "pasted"], [@table.reload.game_url, @table.game_link_source]

    post session_path, params: { session: { email_address: users(:player_two).email_address, password: "password123" } }
    get league_path(@league, tab: "mine")
    assert_select "a[data-game-link][href=?]", URL
  end

  test "someone not at a table in play cannot paste one" do
    reply = send_link(URL, user: 5)

    assert_equal I18n.t("discord.results.no_table"), reply.dig("data", "embeds", 0, "description")
  end

  test "only an https link of at most 300 characters is kept" do
    ["http://spelltable.wizards.com/game/abc", "javascript:alert(1)", "https://x.io/#{'a' * 300}"].each do |url|
      reply = send_link(url, user: 2)

      assert_equal I18n.t("discord.link.invalid"), reply.dig("data", "embeds", 0, "description")
    end
    assert_nil @table.reload.game_url
  end

  private

  def send_link(url, user:)
    with_discord { post_interaction(discord_command("link", user: user, options: { "url" => url })) }
    assert_response :success
    response.parsed_body
  end
end
