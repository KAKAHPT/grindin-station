# frozen_string_literal: true

require "test_helper"

# The one message each league table has in the channel, in every state.
class DiscordTableMessageTest < ActiveSupport::TestCase
  include DiscordLeague

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
  end

  test "a waiting table counts its seats and has Join and Leave" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])

    message = Discord::TableMessage.for(table, locale: :en)

    assert_includes message[:embeds][0][:title], "1/4"
    assert_includes message[:embeds][0][:description], "<@#{discord_uid(1)}>"
    ids = message[:components][0][:components].pluck(:custom_id)
    assert_equal ["t:#{table.id}:join", "t:#{table.id}:leave"], ids
    assert_equal({ parse: [] }, message[:allowed_mentions])
  end

  test "a closed pod mentions the four in seat order and offers I won and Draw" do
    pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    table = pod.league_table

    message = Discord::TableMessage.for(table, locale: :en)

    order = pod.seatings.map { |seating| @players.index(seating.event_participant) + 1 }
    mentions = order.map { |n| "<@#{discord_uid(n)}>" }
    assert_equal mentions, message[:content].scan(/<@\d+>/)
    lines = message[:embeds][0][:description].lines
    mentions.each_with_index { |mention, i| assert_includes lines[i], mention }
    assert_equal order.map { |n| discord_uid(n) }, message[:allowed_mentions][:users]
    ids = message[:components][0][:components].pluck(:custom_id)
    assert_equal ["t:#{table.id}:won", "t:#{table.id}:draw"], ids
  end

  test "a finished game names the winner and the points won, and holds no e-mail" do
    pod = LeagueBuilder.fill_table!(@league, @players.first(4))
    winner = pod.seatings.first.event_participant
    Results::Apply.call(pod: pod, type: "Win", winner: winner)
    pod.reload

    message = Discord::TableMessage.for(pod.league_table.reload, locale: :en)

    assert_includes message[:embeds][0][:description],
                    I18n.t("discord.table.won", name: winner.name, points: "+300")
    assert_empty message[:components]
    assert_no_match(/@example\.com/, message.except(:files).to_json)
    assert_equal "attachment://result.png", message[:embeds][0].dig(:image, :url)
    assert_equal [{ id: 0, filename: "result.png" }], message[:attachments]
    assert_equal "\x89PNG".b, message[:files].sole[:data].byteslice(0, 4)
  end

  test "an expired table says so, with no buttons, in the channel's language" do
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])
    table.update!(state: "expired")

    message = Discord::TableMessage.for(table, locale: :pt)

    assert_equal I18n.t("discord.table.expired.title", name: @players[0].name, locale: :pt), message[:embeds][0][:title]
    assert_empty message[:components]
  end

  test "a name cannot ping or format the channel" do
    users(:player_one).update!(name: "*@everyone*")
    table = Leagues::Tables::Open.call(league: @league, participant: @players[0])

    message = Discord::TableMessage.for(table, locale: :en)

    assert_includes message[:embeds][0][:title], "\\*@everyone\\*"
    assert_equal({ parse: [] }, message[:allowed_mentions])
  end
end
