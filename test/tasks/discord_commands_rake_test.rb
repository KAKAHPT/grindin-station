# frozen_string_literal: true

require "test_helper"
require "rake"

# Each deploy runs discord:commands; a site without the bot's keys skips it.
class DiscordCommandsRakeTest < ActiveSupport::TestCase
  include DiscordSigning

  setup do
    Rails.application.load_tasks unless Rake::Task.task_defined?("discord:commands")
    Rake::Task["discord:commands"].reenable
  end

  test "registers the commands when the bot's keys are set" do
    stub = stub_request(:put, "https://discord.com/api/v10/applications/100000000000000001/commands")
      .to_return(status: 200, body: "[]")

    output = with_discord { capture_io { Rake::Task["discord:commands"].invoke }.first }

    assert_requested stub
    assert_includes output, "registered"
  end

  test "does nothing without the keys" do
    output = with_env("DISCORD_BOT_TOKEN" => nil) { capture_io { Rake::Task["discord:commands"].invoke }.first }

    assert_not_requested :put, /discord\.com/
    assert_includes output, "not set"
  end
end
