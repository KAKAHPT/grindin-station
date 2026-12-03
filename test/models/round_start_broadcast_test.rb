# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

# Starting the round's clock pushes every player's table again: the report buttons (I won, Draw) appear on the
# open "My table" pages at once, without a reload.
class RoundStartBroadcastTest < ActiveJob::TestCase
  include Turbo::Broadcastable::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @tournament.update!(self_report_enabled: true)
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true)
    @player = @round.pods.first.seatings.first.event_participant
    clear_enqueued_jobs
  end

  test "starting the clock pushes the tables, with the report buttons" do
    @round.update!(started_at: Time.current)

    assert_enqueued_with(job: Live::BroadcastRoundJob, args: [@round, { tables: true, request_id: nil }])
    streams =
      capture_turbo_stream_broadcasts(LiveBroadcasts.table_stream(@tournament, @player, :en)) do
        perform_enqueued_jobs(only: Live::BroadcastRoundJob)
      end
    assert_includes streams.sole.to_html, "data-report-buttons"
  end
end
