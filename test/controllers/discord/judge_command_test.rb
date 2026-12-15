# frozen_string_literal: true

require "test_helper"

# /judge: a judge called to the asker's table, as the league page's Call a judge, and the channel told.
class DiscordJudgeCommandTest < ActionDispatch::IntegrationTest
  include DiscordLeague
  include DiscordSigning

  setup do
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
  end

  test "/judge calls a judge to the asker's table and tells the channel, mentioning the staff role and the four" do
    league = discord_league(players: 5)
    players = league.event_participants.order(:created_at).to_a
    pod = LeagueBuilder.fill_table!(league, players.first(4))

    reply = command(league, "judge")

    call = JudgeCall.find_by!(pod: pod, status: "open")
    assert_equal players[0], call.participant
    assert_nil reply.dig("data", "flags")
    text = reply.dig("data", "content")
    assert_includes text, "<@&603>"
    (1..4).each { |n| assert_includes text, "<@#{discord_uid(n)}>" }
    mentions = reply.dig("data", "allowed_mentions")
    assert_equal [[], ["603"]], mentions.values_at("parse", "roles")
    assert_equal (1..4).map { |n| discord_uid(n) }, mentions["users"].sort
    button = reply.dig("data", "components", 0, "components", 0)
    assert_equal "http://www.example.com/organizer/leagues/#{league.id}?tab=judge", button["url"]

    assert_no_difference("JudgeCall.count") { command(league, "judge", user: 2) }
  end

  test "/judge with the Judge Center off, or away from a table, answers privately and calls nobody" do
    league = discord_league(players: 5)
    reply = command(league, "judge")
    assert_equal I18n.t("discord.results.no_table"), reply.dig("data", "embeds", 0, "description")

    league.update!(judge_center_enabled: false)
    LeagueBuilder.fill_table!(league, league.event_participants.order(:created_at).first(4))
    reply = command(league, "judge")

    assert_equal I18n.t("discord.judge.judges_off"), reply.dig("data", "embeds", 0, "description")
    assert_equal 64, reply.dig("data", "flags")
    assert_equal 0, JudgeCall.count
  end

  private

  def command(league, name, user: 1)
    assert league.discord_link
    with_discord { post_interaction(discord_command(name, user: user)) }
    assert_response :success
    response.parsed_body
  end
end
