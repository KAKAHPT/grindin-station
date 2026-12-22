# frozen_string_literal: true

require "test_helper"

# The Discord names an event shows stay current (owner, 2026-12-22): the bot asks Discord for the username of the
# players of events that show it, each at most once every 12 hours.
module Discord
  class RefreshNamesJobTest < ActiveJob::TestCase
    include DiscordSigning

    setup do
      @event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                       state: :registration_open)
      @user = @event.event_participants.first.player.user
      @identity = @user.identities.create!(provider: "discord", uid: "4242", name: "old_name")
    end

    def user_lookup(username: "new_name", status: 200)
      stub_request(:get, "https://discord.com/api/v10/users/4242")
        .to_return(status: status, body: { id: "4242", username: username }.to_json,
                   headers: { "Content-Type" => "application/json" })
    end

    test "an event showing Discord names gets each player's current username" do
      @event.update!(player_names: "both")
      lookup = user_lookup
      with_discord { RefreshNamesJob.perform_now }
      assert_requested lookup
      assert_equal "new_name", @identity.reload.name
      assert_not_nil @identity.name_checked_at
    end

    test "picking a Discord choice asks at once; Name does not" do
      assert_enqueued_with(job: RefreshNamesJob) { @event.update!(player_names: "discord") }
      assert_no_enqueued_jobs(only: RefreshNamesJob) { @event.update!(player_names: "name") }
    end

    test "an event showing only names asks nothing" do
      lookup = user_lookup
      with_discord { RefreshNamesJob.perform_now }
      assert_not_requested lookup
    end

    test "a name checked in the last 12 hours is not asked again" do
      @event.update!(player_names: "discord")
      @identity.update!(name_checked_at: 2.hours.ago)
      lookup = user_lookup
      with_discord { RefreshNamesJob.perform_now }
      assert_not_requested lookup
    end

    test "a finished event older than a week asks nothing" do
      @event.update_columns(player_names: "discord", state: "finished", end_time: 10.days.ago) # rubocop:disable Rails/SkipsModelValidations
      lookup = user_lookup
      with_discord { RefreshNamesJob.perform_now }
      assert_not_requested lookup
    end

    test "an unknown Discord user keeps the name and waits 12 hours" do
      @event.update!(player_names: "discord")
      user_lookup(status: 404)
      with_discord { RefreshNamesJob.perform_now }
      assert_equal "old_name", @identity.reload.name
      assert_not_nil @identity.name_checked_at
    end

    test "without the bot's token nothing is asked" do
      @event.update!(player_names: "discord")
      lookup = user_lookup
      RefreshNamesJob.perform_now
      assert_not_requested lookup
    end

    test "Discord's rate limit stops the run without an error" do
      @event.update!(player_names: "discord")
      stub_request(:get, "https://discord.com/api/v10/users/4242")
        .to_return(status: 429, body: { retry_after: 3 }.to_json, headers: { "Content-Type" => "application/json" })
      with_discord { assert_nothing_raised { RefreshNamesJob.perform_now } }
      assert_nil @identity.reload.name_checked_at
    end
  end
end
