# frozen_string_literal: true

require "test_helper"
require "turbo/broadcastable/test_helper"

# Close round's own part of the organizer's round page goes out with every table's change, or its line ("2 tables still
# to finish: 4, 7") and its colour would be old (owner, 2026-12-24).
class CloseRoundBroadcastTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include Turbo::Broadcastable::TestHelper

  setup do
    @tournament = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @tournament.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod, @other = @round.pods.order(:number).to_a
    clear_enqueued_jobs
  end

  test "each table's change tells the round page which tables are still to finish" do
    perform_enqueued_jobs { Results::Apply.call(pod: @other, type: "Draw") }
    assert_match(/1 table still to finish: #{@pod.number}\b/, parts.last.to_html)
    assert_includes parts.last.to_html, "btn-secondary"
    assert_match(/1 mesa por terminar: #{@pod.number}\b/, parts(:pt).last.to_html)

    perform_enqueued_jobs { Results::Apply.call(pod: @pod, type: "Win", winner: @pod.event_participants.first) }
    assert_not_includes parts.last.to_html, "still to finish"
    assert_includes parts.last.to_html, "btn-primary"

    perform_enqueued_jobs { JudgeCalls::Open.call(event: @tournament, pod: @pod, reason: "Rules question") }
    assert_match(/1 table still to finish: #{@pod.number}\b/, parts.last.to_html)
  end

  test "a closed round has no Close round to update" do
    @round.update_columns(finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

    perform_enqueued_jobs { Results::Apply.call(pod: @pod, type: "Draw") }
    assert_empty parts
  end

  private

  def parts(locale = :en)
    capture_turbo_stream_broadcasts(LiveBroadcasts.round_stream(@round.id, locale))
      .select { |part| part["target"] == "round_#{@round.id}_close" }
  end
end
