# frozen_string_literal: true

require "test_helper"

# What the bot posts in a league's channel by itself: the top 16 after each game (or once a day, or never), a table
# about to expire, a full table without a result for 7 days, and the league's start, close and cut.
class DiscordAutomaticPostsTest < ActiveJob::TestCase
  include DiscordLeague
  include DiscordSigning

  MESSAGES = "https://discord.com/api/v10/channels/#{DiscordLeague::CHANNEL}/messages".freeze

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    stub_request(:any, %r{\Ahttps://discord\.com/api/}).to_return(status: 200,
                                                                  body: { id: "990000000000000001" }.to_json)
  end

  test "one standings post per finished game, none for a correction, none when never" do
    pod = run_jobs { LeagueBuilder.fill_table!(@league, @players.first(4)) }

    run_jobs { Results::Apply.call(pod: pod, type: "Win", winner: @players[1]) }
    assert_equal 1, posts_with("```ansi").size
    assert_includes posts_with("```ansi").first.dig("embeds", 0, "description"), @players[1].name

    run_jobs { Results::Apply.call(pod: pod, type: "Win", winner: @players[2]) }
    assert_equal 1, posts_with("```ansi").size

    @league.discord_link.update!(standings_post: "never")
    other = run_jobs { LeagueBuilder.fill_table!(@league, [@players[4], *@players.first(3)]) }
    run_jobs { Results::Apply.call(pod: other, type: "Draw") }
    assert_equal 1, posts_with("```ansi").size
  end

  # Owner, 2026-12-23: the bot always speaks English, also for a league that had picked another language before.
  test "the channel's messages are in English whatever the league had picked" do
    @league.discord_link.update_columns(language: "pt") # rubocop:disable Rails/SkipsModelValidations
    I18n.with_locale(:pt) do
      pod = run_jobs { LeagueBuilder.fill_table!(@league, @players.first(4)) }
      run_jobs { Results::Apply.call(pod: pod, type: "Win", winner: @players[1]) }
    end

    titles = posts_with("```ansi").map { it.dig("embeds", 0, "title") }
    assert_equal [I18n.t("discord.standings.title", league: @league.name, locale: :en)], titles
    called = posts.pluck("content").compact.join
    assert_includes called, I18n.t("discord.table.playing.call", locale: :en)
  end

  test "the daily standings post goes once to each league set to daily" do
    @league.discord_link.update!(standings_post: "daily")
    other = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer))
    LeagueDiscordLink.create!(league: other, guild_id: DiscordLeague::GUILD, channel_id: "702",
                              player_role_ids: ["601"], connected_at: Time.current)

    with_discord { Discord::PostStandingsJob.perform_now }

    assert_equal 1, posts_with("```ansi").size
    assert_not_requested :post, "https://discord.com/api/v10/channels/702/messages"
  end

  test "a league whose channel refuses the bot does not stop the daily post of the others" do
    @league.discord_link.update!(standings_post: "daily")
    other = LeagueBuilder.build(players: 2, organizer: event_organizers(:standard_organizer), state: :play)
    LeagueDiscordLink.create!(league: other, guild_id: DiscordLeague::GUILD, channel_id: "702",
                              player_role_ids: ["601"], connected_at: Time.current, standings_post: "daily")
    stub_request(:post, "https://discord.com/api/v10/channels/702/messages")
      .to_return(status: 403, body: { code: 50_001, message: "Missing Access" }.to_json)

    with_discord { Discord::PostStandingsJob.perform_now }

    assert_equal 1, posts_with("```ansi").size
  end

  test "start, close and cut are posted once each, the cut with its tables" do
    @league.update_columns(state: League.states.fetch("registration_closed"), min_games_for_cut: 0, top_cut_size: 4) # rubocop:disable Rails/SkipsModelValidations
    organizer = users(:organizer_user)

    run_jobs { Leagues::Lifecycle.start(@league.reload, by: organizer) }
    run_jobs { assert_raises(Leagues::Lifecycle::NotAllowed) { Leagues::Lifecycle.start(@league, by: organizer) } }
    run_jobs { Leagues::Lifecycle.close(@league.reload, by: organizer) }
    run_jobs { Leagues::Lifecycle.make_cut(@league.reload, by: organizer) }

    titles = posts.filter_map { it.dig("embeds", 0, "title") }
    assert_equal 1, titles.count(I18n.t("discord.posts.started", league: @league.name))
    assert_equal 1, titles.count(I18n.t("discord.posts.closed", league: @league.name))
    cut = posts.find { it.dig("embeds", 0, "title") == I18n.t("discord.posts.cut", size: 4) }
    assert cut
    lines = cut.dig("embeds", 0, "description").lines
    assert_equal 1, lines.size, "one line per cut table"
    assert_equal 4, lines.first.scan(/<@\d+>/).size
    assert_equal 4, cut.dig("allowed_mentions", "users").size
  end

  test "a waiting table is announced once, 15 minutes before it expires" do
    table = run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }
    start = table.created_at.change(sec: 0)

    [100, 104, 105, 106].each do |minutes|
      travel_to(start + minutes.minutes + 5.seconds) { run_jobs { Leagues::ExpireTablesJob.perform_now } }
    end

    expiring = posts.select { it.dig("embeds", 0, "title") == I18n.t("discord.posts.expiring", name: @players[0].name) }
    assert_equal 1, expiring.size
  end

  test "a full table without a result for 7 days is posted once, for the staff role" do
    pod = run_jobs { LeagueBuilder.fill_table!(@league, @players.first(4)) }

    travel 8.days do
      run_jobs { Leagues::FlagStaleTablesJob.perform_now }
      run_jobs { Leagues::FlagStaleTablesJob.perform_now }
    end

    stale = posts.select { it["content"].to_s.include?("<@&603>") }
    assert_equal 1, stale.size
    assert_equal ["603"], stale.first.dig("allowed_mentions", "roles")
    assert_includes stale.first.dig("embeds", 0, "description"), I18n.t("leagues.game", n: pod.round.number)
  end

  private

  def run_jobs(&block) = with_discord { perform_enqueued_jobs(&block) }

  def posts
    requests = WebMock::RequestRegistry.instance.requested_signatures.hash.keys
    requests.select { it.method == :post && it.uri.path == URI(MESSAGES).path }.map { discord_payload(it) }
  end

  def posts_with(text) = posts.select { it.dig("embeds", 0, "description").to_s.include?(text) }
end
