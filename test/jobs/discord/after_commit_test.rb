# frozen_string_literal: true

require "test_helper"

# The bot's jobs are queued only once the change that asked for them is saved: Solid Queue has its own database and
# a worker could otherwise read the table, the result or the standings from before the change (a table message left
# at "playing", the top 16 from before the game).
class DiscordAfterCommitTest < ActiveJob::TestCase
  include DiscordLeague
  include DiscordSigning

  JOBS = [Discord::SyncTableJob, Discord::AnnounceJob, Discord::MeCardJob, Convoke::CreateGameJob].freeze

  test "every job of the bot waits for the transaction that queued it" do
    JOBS.each { assert it.enqueue_after_transaction_commit, "#{it} waits for the commit" }
  end

  test "the /me card's job never writes Discord's interaction token to the log" do
    assert_not Discord::MeCardJob.log_arguments?
  end

  test "a result reported in a transaction queues the table's sync only after the commit" do
    league = discord_league(players: 4)
    pod = LeagueBuilder.fill_table!(league, league.event_participants.order(:created_at).to_a)
    with_discord do
      clear_enqueued_jobs
      ApplicationRecord.transaction(requires_new: true) do
        Discord::SyncTableJob.later(pod.league_table)
        assert_no_enqueued_jobs only: Discord::SyncTableJob
      end
      assert_enqueued_jobs 1, only: Discord::SyncTableJob
    end
  end
end
