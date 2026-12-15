# frozen_string_literal: true

require "test_helper"

# Each league table has one message in the channel: posted the first time, edited afterwards, whether the change
# came from Discord or from the site.
class DiscordSyncTableJobTest < ActiveJob::TestCase
  include DiscordLeague
  include DiscordSigning

  MESSAGES = "https://discord.com/api/v10/channels/#{DiscordLeague::CHANNEL}/messages".freeze
  MESSAGE = "#{MESSAGES}/990000000000000001".freeze

  setup do
    @league = discord_league
    @players = @league.event_participants.order(:created_at).to_a
    @post = stub_request(:post, MESSAGES).to_return(status: 200, body: { id: "990000000000000001" }.to_json)
    @edit = stub_request(:patch, MESSAGE).to_return(status: 200, body: "{}")
  end

  test "posts once, then edits the same message" do
    table = run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }

    assert_requested @post, times: 1
    assert_equal "990000000000000001", table.reload.discord_message_id
    assert_equal DiscordLeague::CHANNEL, table.discord_channel_id

    run_jobs { Leagues::Tables::Join.call(table: table, participant: @players[1]) }

    assert_requested @post, times: 1
    assert_requested(:patch, MESSAGE) { |req| JSON.parse(req.body).dig("embeds", 0, "title").include?("2/4") }
  end

  test "a waiting table that fills calls its four once, in a new message that pings them" do
    table = run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }
    run_jobs { @players[1..3].each { Leagues::Tables::Join.call(table: table.reload, participant: it) } }

    calls = calls_for_the_four
    assert_equal 1, calls.size, "one call for the four"
    call = calls.sole
    assert_equal "990000000000000001", call.dig("message_reference", "message_id")
    assert_equal 4, call.dig("allowed_mentions", "users").size
    assert_equal 4, call["content"].scan(/<@\d+>/).size
    assert_not_nil table.reload.discord_called_at

    run_jobs { Discord::SyncTableJob.perform_later(table.id) }
    assert_equal 1, calls_for_the_four.size
  end

  test "a table closed on the site edits its message too" do
    table = run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }

    run_jobs { Leagues::Tables::Close.call(table: table, participant: @players[0]) }

    assert_requested(:patch, MESSAGE) { |req| JSON.parse(req.body)["components"] == [] }
  end

  test "a finished game edits its message with the result" do
    pod = run_jobs { LeagueBuilder.fill_table!(@league, @players.first(4)) }
    winner = pod.seatings.first.event_participant

    run_jobs { Results::Apply.call(pod: pod, type: "Win", winner: winner) }

    assert_requested(:patch, MESSAGE) do |req|
      next false unless req.headers["Content-Type"].to_s.start_with?("multipart/form-data")

      payload = discord_payload(req)
      payload.dig("embeds", 0, "description").to_s.include?(winner.name) &&
        payload.dig("embeds", 0, "image", "url") == "attachment://result.png" &&
        req.body.b.include?(%(name="files[0]"; filename="result.png").b) && req.body.b.include?("\x89PNG".b)
    end
  end

  test "a message deleted in Discord is posted again" do
    table = run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }
    stub_request(:patch, MESSAGE).to_return(status: 404, body: { code: 10_008 }.to_json)

    run_jobs { Leagues::Tables::Join.call(table: table, participant: @players[1]) }

    assert_requested @post, times: 2
  end

  test "nothing is sent for a league without Discord, or with the module off" do
    plain = LeagueBuilder.build(players: 1, organizer: event_organizers(:standard_organizer))
    run_jobs { Leagues::Tables::Open.call(league: plain, participant: plain.event_participants.first) }

    Features.settings = Features.settings.merge(discord: false)
    run_jobs { Leagues::Tables::Open.call(league: @league, participant: @players[0]) }

    assert_not_requested @post
  ensure
    Features.settings = nil
  end

  private

  # The bot's posts that reply to a table's message (the call of its four).
  def calls_for_the_four
    requests = WebMock::RequestRegistry.instance.requested_signatures.hash.keys
    requests.select { it.method == :post && it.uri.path == URI(MESSAGES).path }
      .map { discord_payload(it) }.select { it["message_reference"] }
  end

  def run_jobs(&block) = with_discord { perform_enqueued_jobs(&block) }
end
