# frozen_string_literal: true

require "test_helper"

# When a league table fills, Convoke makes its online game (a private cEDH Commander table with the Discord
# players in seat order) and the table's Discord message gets the link; when Convoke fails, the message says to
# paste one with /link.
class ConvokeCreateGameJobTest < ActiveJob::TestCase
  include DiscordLeague
  include DiscordSigning

  CONVOKE = "https://api.convoke.games/api/game/create-game"
  MESSAGES = "https://discord.com/api/v10/channels/#{DiscordLeague::CHANNEL}/messages".freeze
  GAME = "https://www.convoke.games/en/play/abc123"

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    stub_request(:post, MESSAGES).to_return(status: 200, body: { id: "990000000000000001" }.to_json)
    stub_request(:patch, "#{MESSAGES}/990000000000000001").to_return(status: 200, body: "{}")
  end

  test "a full table asks Convoke for a private cEDH game with the Discord players in seat order" do
    stub_request(:post, CONVOKE)
      .to_return(status: 200, body: { url: GAME, password: "pw1" }.to_json)

    @league.discord_link.update_columns(language: "pt") # rubocop:disable Rails/SkipsModelValidations -- an older choice
    pod = fill

    assert_requested(:post, CONVOKE, headers: { "x-api-key" => "test-convoke-key" }) do |req|
      body = JSON.parse(req.body)
      order = pod.seatings.map { |seating| @players.index(seating.event_participant) + 1 }
      body["isPublic"] == false && body["format"] == "commander" && body["bracketLevel"] == "CEDH" &&
        body["seatLimit"] == 4 && body["language"] == "en" && body["discordGuild"] == DiscordLeague::GUILD &&
        body["discordPlayers"].pluck("id") == order.map { |n| discord_uid(n) } &&
        body["discordPlayers"].pluck("name") == order.map { |n| "dc#{n}" } && req.body.exclude?("@example.com")
    end
    table = pod.league_table.reload
    assert_equal [GAME, "pw1", "convoke"], [table.game_url, table.game_password, table.game_link_source]
    assert_requested(:patch, "#{MESSAGES}/990000000000000001") do |req|
      JSON.parse(req.body)["components"].flat_map { |row| row["components"] }.any? { |button| button["url"] == GAME }
    end
  end

  test "when Convoke fails the message says to paste a link" do
    stub_request(:post, CONVOKE).to_return(status: 500, body: "{}")

    table = fill.league_table.reload

    assert_equal "failed", table.game_link_source
    assert_nil table.game_url
    assert_requested(:patch, "#{MESSAGES}/990000000000000001") do |req|
      JSON.parse(req.body).dig("embeds", 0, "description").include?(I18n.t("discord.table.no_link"))
    end
  end

  test "a Convoke answer that is not an https link is not kept" do
    stub_request(:post, CONVOKE).to_return(status: 200, body: { url: "javascript:alert(1)" }.to_json)

    assert_nil fill.league_table.reload.game_url
  end

  test "nothing is asked with the league's Convoke switch off or without a key" do
    convoke = stub_request(:post, CONVOKE)
    @league.discord_link.update!(convoke: false)
    fill

    assert_not_requested convoke
  end

  private

  def fill
    with_convoke do
      with_discord { perform_enqueued_jobs { LeagueBuilder.fill_table!(@league, @players.first(4)) } }
    end
  end

  def with_convoke
    ENV["CONVOKE_API_KEY"] = "test-convoke-key"
    yield
  ensure
    ENV.delete("CONVOKE_API_KEY")
  end
end
