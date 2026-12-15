# frozen_string_literal: true

require "test_helper"

# Results from Discord, as on the league page: I won (then a private "Confirm you won? Yes · No"), Draw, Confirm in
# a league that asks for it, /won, /draw and /correction. Only the players at the table report.
class DiscordResultCommandsTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning
  include ActiveJob::TestHelper

  MESSAGES = "https://discord.com/api/v10/channels/#{DiscordLeague::CHANNEL}/messages".freeze

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    @pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    @table = @pod.league_table
    @table.update_columns(discord_message_id: "990000000000000001", discord_channel_id: DiscordLeague::CHANNEL) # rubocop:disable Rails/SkipsModelValidations
    stub_request(:post, MESSAGES).to_return(status: 200, body: { id: "990000000000000001" }.to_json)
    @edit = stub_request(:patch, "#{MESSAGES}/990000000000000001").to_return(status: 200, body: "{}")
  end

  test "I won asks privately first; Yes closes the game and the table message shows the result" do
    reply = press("t:#{@table.id}:won", user: 2)

    assert_equal 64, reply.dig("data", "flags")
    assert_equal I18n.t("discord.results.confirm_won"), embed(reply)["title"]
    assert_equal ["t:#{@table.id}:won_yes", "t:#{@table.id}:won_no"], buttons(reply).pluck("custom_id")
    assert_not @pod.reload.finished?

    reply = perform_enqueued_jobs(only: Discord::SyncTableJob) { press("t:#{@table.id}:won_yes", user: 2) }

    assert_equal 7, reply["type"]
    assert_equal I18n.t("leagues.tables.notices.reported"), embed(reply)["description"]
    assert_predicate @pod.reload, :finished?
    assert_equal 1, @players[1].reload.number_of_wins
    assert_requested(:patch, "#{MESSAGES}/990000000000000001") do |req|
      discord_payload(req).dig("embeds", 0, "title") == I18n.t("discord.table.finished.title", game: @pod.round.number)
    end
  end

  test "No reports nothing" do
    reply = press("t:#{@table.id}:won_no", user: 2)

    assert_equal 7, reply["type"]
    assert_equal I18n.t("discord.results.not_reported"), embed(reply)["description"]
    assert_not @pod.reload.finished?
  end

  test "someone not at the table cannot report" do
    reply = press("t:#{@table.id}:won_yes", user: 5)

    assert_equal I18n.t("results.not_allowed.not_seated"), embed(reply)["description"]
    assert_not @pod.reload.finished?
  end

  test "a second report is refused" do
    press("t:#{@table.id}:draw", user: 1)

    reply = press("t:#{@table.id}:won_yes", user: 2)

    assert_equal I18n.t("results.not_allowed.already_finished"), embed(reply)["description"]
    assert_equal 0, @players[1].reload.number_of_wins
  end

  test "in a league that asks for it the message offers Confirm to the others, and Confirm closes the game" do
    @league.update!(result_confirmation: "one")

    perform_enqueued_jobs(only: Discord::SyncTableJob) { press("t:#{@table.id}:won_yes", user: 2) }

    assert_not @pod.reload.finished?
    assert_requested(:patch, "#{MESSAGES}/990000000000000001") do |req|
      JSON.parse(req.body)["components"].flat_map { |row| row["components"] }.pluck("custom_id") ==
        ["t:#{@table.id}:confirm"]
    end
    assert_equal 3, Notification.where(kind: "league_confirm_result").count

    reply = press("t:#{@table.id}:confirm", user: 3)

    assert_equal I18n.t("leagues.tables.notices.confirmed"), embed(reply)["description"]
    assert_predicate @pod.reload, :finished?
  end

  test "/won asks the same private question for the player's own table; /draw closes it as a draw" do
    reply = send_discord(discord_command("won", user: 3))
    assert_equal ["t:#{@table.id}:won_yes", "t:#{@table.id}:won_no"], buttons(reply).pluck("custom_id")

    send_discord(discord_command("draw", user: 3))
    assert_predicate @pod.reload, :finished?
    assert_equal(0, @players.sum { |player| player.reload.number_of_wins })
  end

  test "/won without a table in play says so" do
    reply = send_discord(discord_command("won", user: 5))

    assert_equal I18n.t("discord.results.no_table"), embed(reply)["description"]
  end

  test "/correction asks the staff about the player's last game, as on the site" do
    press("t:#{@table.id}:won_yes", user: 2)

    reply = send_discord(discord_command("correction", user: 3, options: { "reason" => "I won that game" }))

    assert_equal I18n.t("leagues.tables.notices.correction_requested"), embed(reply)["description"]
    assert_predicate @table.reload, :correction_pending?
    assert_equal "I won that game", @table.correction_reason
  end

  test "the site's report still closes the game and tells the others" do
    post session_path, params: { session: { email_address: users(:player_two).email_address, password: "password123" } }
    assert_difference -> { Notification.where(kind: "league_result_reported").count }, 3 do
      post report_league_table_path(@league, @table), params: { result: "win" }
    end
    assert_predicate @pod.reload, :finished?
  end

  private

  def press(custom_id, user:) = send_discord(discord_button(custom_id, user: user))

  def send_discord(payload)
    with_discord { post_interaction(payload) }
    assert_response :success
    response.parsed_body
  end

  def embed(reply) = reply.dig("data", "embeds", 0)

  def buttons(reply) = reply.dig("data", "components").flat_map { |row| row["components"] }
end
