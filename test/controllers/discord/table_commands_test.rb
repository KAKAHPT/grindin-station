# frozen_string_literal: true

require "test_helper"

# Tables from Discord: /lfg, the Join and Leave buttons on the table message, /start3 and /tables, through the
# signed endpoint. The table message itself is posted by Discord::SyncTableJob (stubbed here).
class DiscordTableCommandsTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
  end

  test "/lfg opens a table for the player and answers privately" do
    assert_includes Discord::Commands::NAMES, "lfg"
    assert_not_includes Discord::Commands::NAMES, "open"
    reply = send_discord(discord_command("lfg"))

    assert_equal 64, reply.dig("data", "flags")
    table = @league.league_tables.sole
    assert_equal @players[0], table.opener
    assert_equal I18n.t("discord.tables.opened"), reply.dig("data", "embeds", 0, "description")
  end

  test "/lfg and Join answer a suspended player with the site's own refusal" do
    @players[0].update!(suspended_until: 2.days.from_now, suspension_reason: "Late twice")

    reply = send_discord(discord_command("lfg"))

    assert_equal I18n.t("leagues.tables.not_allowed.suspended"), reply.dig("data", "embeds", 0, "description")
    assert_empty @league.league_tables

    table = Leagues::Tables::Open.call(league: @league, participant: @players[1])
    reply = send_discord(discord_button("t:#{table.id}:join", user: 1))

    assert_equal I18n.t("leagues.tables.not_allowed.suspended"), reply.dig("data", "embeds", 0, "description")
    assert_not_includes table.reload.participants, @players[0]
  end

  test "/lfg without a registration says so and opens nothing" do
    @players[0].destroy!

    reply = send_discord(discord_command("lfg"))

    assert_equal I18n.t("discord.not_registered"), reply.dig("data", "embeds", 0, "description")
    assert_empty @league.league_tables
  end

  test "Join seats a player who holds the second of the league's roles" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])

    reply = send_discord(discord_button("t:#{table.id}:join", user: 2, roles: ["602"]))

    assert_equal I18n.t("discord.tables.joined"), reply.dig("data", "embeds", 0, "description")
    assert_includes table.reload.participants, @players[1]
  end

  test "Join without any of the league's roles is refused privately" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])

    reply = send_discord(discord_button("t:#{table.id}:join", user: 2, roles: ["999"]))

    assert_equal 64, reply.dig("data", "flags")
    assert_equal I18n.t("discord.refused.no_role.title"), reply.dig("data", "embeds", 0, "title")
    assert_not_includes table.reload.participants, @players[1]
  end

  test "a button of another league's table does nothing here" do
    other = LeagueBuilder.build(players: 1, organizer: event_organizers(:standard_organizer))
    table = Leagues::Tables::Open.call(league: other, participant: other.event_participants.first)

    reply = send_discord(discord_button("t:#{table.id}:join", user: 2))

    assert_equal I18n.t("discord.tables.gone"), reply.dig("data", "embeds", 0, "description")
    assert_equal 1, table.reload.seats.count
  end

  test "the last seat goes to one press; the next is told the table is not waiting" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    @players[1..2].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }

    send_discord(discord_button("t:#{table.id}:join", user: 4))
    reply = send_discord(discord_button("t:#{table.id}:join", user: 5))

    assert_equal I18n.t("leagues.tables.not_allowed.not_waiting"), reply.dig("data", "embeds", 0, "description")
    assert_predicate table.reload, :filled?
    assert_equal 1, Pod.where(id: table.pod_id).count
    assert_not_includes table.participants, @players[4]
  end

  test "Leave frees the seat; the opener is told to close instead" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    Leagues::Tables::Join.call(table: table, participant: @players[1])

    reply = send_discord(discord_button("t:#{table.id}:leave", user: 2))
    assert_equal I18n.t("discord.tables.left"), reply.dig("data", "embeds", 0, "description")
    assert_not_includes table.reload.participants, @players[1]

    reply = send_discord(discord_button("t:#{table.id}:leave", user: 1))
    assert_equal I18n.t("leagues.tables.not_allowed.opener_closes"), reply.dig("data", "embeds", 0, "description")
  end

  test "/start3 starts the opener's table of three when the league allows it" do
    @league.update!(pods_of_three: true)
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    @players[1..2].each { |participant| Leagues::Tables::Join.call(table: table, participant: participant) }

    reply = send_discord(discord_command("start3"))

    assert_equal I18n.t("discord.tables.started"), reply.dig("data", "embeds", 0, "description")
    assert_equal 3, table.reload.pod.seatings.count
  end

  test "/tables lists the waiting tables with a Join for each" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])

    reply = send_discord(discord_command("tables", user: 2))

    buttons = reply.dig("data", "components").flat_map { |row| row["components"] }
    assert_equal ["t:#{table.id}:join"], buttons.pluck("custom_id")
  end

  private

  def send_discord(payload)
    with_discord { post_interaction(payload) }
    assert_response :success
    response.parsed_body
  end
end
