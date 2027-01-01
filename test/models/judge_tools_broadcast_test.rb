# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

# A note or a deck check refreshes the Judge Centers on their own stream (2026-12-12 review): every judge's page,
# the author's own too (no request id, so the page behind the sheet shows the new mark), and never the league's
# other tabs, which listen to the judge calls' stream.
class JudgeToolsBroadcastTest < ActiveJob::TestCase
  include Turbo::Broadcastable::TestHelper

  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @pod = @event.rounds.create!(type: SwissRound, number: 1).pods.first
    @participant = @pod.event_participants.first
    @judge = users(:organizer_user)
    clear_enqueued_jobs
  end

  test "a note refreshes the judge tools stream for everyone, the author included, not the calls stream" do
    Turbo.current_request_id = "request-of-the-author"
    JudgeNotes::Add.call(event: @event, author: @judge, participant: @participant, pod: @pod, body: "Slow play")
    perform_enqueued_jobs(only: Turbo::Streams::BroadcastStreamJob)

    refresh = capture_turbo_stream_broadcasts(LiveBroadcasts.judge_tools_stream(@event.id, :en)).sole
    assert_equal "refresh", refresh["action"]
    assert_nil refresh["request-id"], "the author's own page refreshes too"
    assert_empty capture_turbo_stream_broadcasts(LiveBroadcasts.judge_center_stream(@event.id, :en))
  ensure
    Turbo.current_request_id = nil
  end

  test "a deck check does the same" do
    DeckChecks::Record.call(event: @event, judge: @judge, participant: @participant, pod: @pod, outcome: "ok",
                            body: nil, started_at: 2.minutes.ago)
    perform_enqueued_jobs(only: Turbo::Streams::BroadcastStreamJob)

    assert_equal 1, capture_turbo_stream_broadcasts(LiveBroadcasts.judge_tools_stream(@event.id, :en)).size
    assert_empty capture_turbo_stream_broadcasts(LiveBroadcasts.judge_center_stream(@event.id, :en))
  end

  test "a deck check that gives its table time refreshes what +5 minutes does: the calls' stream and a league's page" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    pod = LeagueBuilder.fill_table!(league, league.event_participants.to_a)
    clear_enqueued_jobs
    DeckChecks::Record.call(event: league, judge: @judge, participant: pod.event_participants.first, pod: pod,
                            outcome: "ok", body: nil, started_at: nil, time: { minutes: "5", known: 0 })
    perform_enqueued_jobs(only: Turbo::Streams::BroadcastStreamJob)

    [LiveBroadcasts.judge_tools_stream(league.id, :en), LiveBroadcasts.judge_center_stream(league.id, :en),
     [league, :tables]].each do |stream|
      assert_equal %w[refresh], capture_turbo_stream_broadcasts(stream).pluck("action"), stream.inspect
    end
  end

  test "a judge at a table refreshes the other Judge Centers; their own page is drawn by its answer" do
    Turbo.current_request_id = "request-of-the-judge"
    JudgeMarks::Watch.call(event: @event, pod: @event.rounds.sole.tap(&:publish!).pods.first, judge: @judge)
    perform_enqueued_jobs(only: Turbo::Streams::BroadcastStreamJob)

    refresh = capture_turbo_stream_broadcasts(LiveBroadcasts.judge_tools_stream(@event.id, :en)).last
    assert_equal %w[refresh request-of-the-judge], refresh.to_h.values_at("action", "request-id")
  ensure
    Turbo.current_request_id = nil
  end
end
