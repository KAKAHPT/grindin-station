# frozen_string_literal: true

require "test_helper"

# /standings and /me: the top 16 and the asker's place from the site's own standings, and the asker's card as a
# picture (answered "deferred", drawn in a job).
class DiscordInfoCommandsTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  WEBHOOK = %r{\Ahttps://discord\.com/api/v10/webhooks/\d+/tok/messages/@original\z}

  setup do
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
  end

  test "/standings lists the top 16 and, below a rule, the asker's own place" do
    league = twenty_players
    reply = command(league, "standings")
    table = reply.dig("data", "embeds", 0, "description")
    lines = table.lines.map(&:chomp).reject { |line| line.start_with?("```") || line.strip.empty? }

    assert_equal 64, reply.dig("data", "flags")
    assert table.start_with?("```ansi\n")
    order = league.standings_order
    places = lines.grep(/\A\e\[[\d;]+m\s*\d+\b/).map { |line| line[/\A\e\[[\d;]+m\s*(\d+)/, 1].to_i }
    assert_equal [*1..16, 18], places
    assert_includes lines.first, order.first.name.first(14)
    assert_includes lines.last, "\e[1;32m"
    assert_includes lines.last, order[17].name
    assert_equal order.index { |row| row.player.user == users(:player_one) }, 17
  end

  test "/standings shows no extra line for a player inside the top 16" do
    league = discord_league(players: 5)
    reply = command(league, "standings")

    assert_equal 5, reply.dig("data", "embeds", 0, "description").scan(/^\e\[[\d;]+m\s*\d+ /).size
  end

  test "/me answers at once, then its card shows the league page's numbers" do
    league = discord_league(players: 5)
    players = league.event_participants.order(:created_at).to_a
    pod = LeagueBuilder.fill_table!(league, players.first(4))
    Results::Apply.call(pod: pod, type: "Win", winner: players[1])

    reply = nil
    perform_enqueued_jobs(only: Discord::MeCardJob) { reply = command(league, "me") }

    assert_equal({ "type" => 5, "data" => { "flags" => 64 } }, reply)
    sign_in_as(users(:player_one))
    get league_path(league, tab: "standings")
    rank = css_select("[data-league-rank]").first.text.strip
    record = css_select("[data-league-record]").first.text.squish
    assert_requested(:patch, WEBHOOK) do |req|
      payload = discord_payload(req)
      text = payload.dig("embeds", 0, "description")
      req.headers["Content-Type"].start_with?("multipart/form-data") && text.include?(rank) &&
        text.include?(record) && text.include?("900") &&
        payload.dig("embeds", 0, "image", "url") == "attachment://me.png"
    end
  end

  test "/me from someone not in the league says so at once" do
    league = discord_league(players: 5)
    league.event_participants.find_by(player: users(:player_one).player).destroy!

    reply = command(league, "me")

    assert_equal I18n.t("discord.not_registered"), reply.dig("data", "embeds", 0, "description")
    assert_no_enqueued_jobs only: Discord::MeCardJob
  end

  private

  # player_one (linked to Discord, the first entry) ends 18th of 20: they and two others lose one game (900), the
  # winner has 1300 and sixteen more have 1000 without games.
  def twenty_players # rubocop:disable Metrics/AbcSize -- twenty entries and one game
    league = discord_league(players: 1)
    15.times { |n| league.event_participants.create!(player_name: "Extra #{n + 1}", accepted_terms: true) }
    losers = Array.new(3) { |n| league.event_participants.create!(player_name: "Table #{n + 1}", accepted_terms: true) }
    me = league.event_participants.find_by!(player: users(:player_one).player)
    pod = LeagueBuilder.fill_table!(league, [me, *losers])
    Results::Apply.call(pod: pod, type: "Win", winner: losers[0])
    league.event_participants.create!(player_name: "Late", accepted_terms: true)
    league.reload
  end

  def command(league, name, user: 1)
    assert league.discord_link
    with_discord { post_interaction(discord_command(name, user: user)) }
    assert_response :success
    response.parsed_body
  end

  def sign_in_as(user)
    post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
  end
end
