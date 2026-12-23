# frozen_string_literal: true

require "test_helper"

# Discord::Client is the only class that talks to Discord: the bot token goes only in the Authorization header,
# a 429 says how long to wait, Discord being down is its own error, and no error carries Discord's own words.
class DiscordClientTest < ActiveSupport::TestCase
  include DiscordSigning

  API = "https://discord.com/api/v10"

  test "the commands are put in one request, the token only in the Authorization header" do
    stub = stub_request(:put, "#{API}/applications/100000000000000001/commands")
      .with(headers: { "Authorization" => "Bot test-bot-token", "Content-Type" => "application/json" })
      .to_return(status: 200, body: "[]")

    with_discord { Discord::Client.new.put_commands(Discord::Commands.list) }

    assert_requested stub
    assert_requested(:put, %r{/commands}) do |request|
      assert_not_includes request.uri.to_s, "test-bot-token"
      assert_not_includes request.body, "test-bot-token"
      true
    end
  end

  test "every command is registered in English alone" do
    list = with_discord { Discord::Commands.list }

    assert_equal Discord::Commands::NAMES.sort, list.pluck(:name).sort
    list.each do |command|
      assert_predicate command[:description], :present?, command[:name]
      assert_operator command[:description].length, :<=, 100, command[:name]
      assert_equal I18n.t("discord.commands.#{command[:name]}.description", locale: :en), command[:description]
      ([command] + command[:options]).each { |entry| assert_not_includes entry.keys, :description_localizations }
      assert_equal [0], command[:contexts], "server channels only"
    end
    deck = list.find { |command| command[:name] == "deck" }
    assert_equal([["link", true]], deck[:options].map { |option| [option[:name], option[:required]] })
  end

  test "a 429 raises RateLimited with Discord's wait" do
    stub_request(:post, "#{API}/channels/42/messages")
      .to_return(status: 429, body: { retry_after: 1.5, message: "You are being rate limited." }.to_json)

    error =
      assert_raises(Discord::RateLimited) do
        with_discord { Discord::Client.new.post_message("42", { content: "hi" }) }
      end
    assert_in_delta 1.5, error.retry_after
    assert_not_includes error.message, "You are being"
  end

  test "a 5xx or a network failure raises Unavailable" do
    stub_request(:patch, "#{API}/channels/42/messages/7").to_return(status: 502, body: "bad gateway")
    assert_raises(Discord::Unavailable) do
      with_discord { Discord::Client.new.edit_message("42", "7", { content: "hi" }) }
    end

    stub_request(:get, "#{API}/guilds/9/roles").to_timeout
    assert_raises(Discord::Unavailable) { with_discord { Discord::Client.new.guild_roles("9") } }
  end

  test "another refusal raises Refused with the status and Discord's code, never its text" do
    stub_request(:get, "#{API}/guilds/9/channels")
      .to_return(status: 403, body: { code: 50_001, message: "Missing Access" }.to_json)

    error = assert_raises(Discord::Refused) { with_discord { Discord::Client.new.guild_channels("9") } }
    assert_equal 403, error.status
    assert_equal 50_001, error.code
    assert_not_includes error.message, "Missing Access"
  end

  test "a message with a picture goes as multipart: the message in payload_json, the PNG in files[0]" do
    stub_request(:patch, "#{API}/channels/42/messages/43").to_return(status: 200, body: "{}")

    with_discord do
      picture = { name: "result.png", data: "\x89PNG-bytes".b }
      Discord::Client.new.edit_message("42", "43", { content: "Olá" }, files: [picture])
    end

    assert_requested(:patch, "#{API}/channels/42/messages/43") do |req|
      body = req.body.b
      req.headers["Content-Type"].start_with?("multipart/form-data; boundary=grindin-") &&
        req.headers["Authorization"].start_with?("Bot ") &&
        body.include?(%(name="payload_json"\r\nContent-Type: application/json\r\n\r\n{"content":"Olá"}).b) &&
        body.include?(%(name="files[0]"; filename="result.png"\r\nContent-Type: image/png\r\n\r\n\x89PNG-bytes).b)
    end
  end

  test "reads and writes answer Discord's JSON" do
    stub_request(:post, "#{API}/channels/42/messages").to_return(status: 200, body: { id: "77" }.to_json)
    stub_request(:get, "#{API}/guilds/9/roles").to_return(status: 200, body: [{ id: "1", name: "Players" }].to_json)
    stub_request(:patch, "#{API}/webhooks/100000000000000001/tok/messages/@original").to_return(status: 200, body: "{}")

    with_discord do
      client = Discord::Client.new
      assert_equal "77", client.post_message("42", { content: "hi" })["id"]
      assert_equal "Players", client.guild_roles("9").first["name"]
      assert_equal({}, client.edit_interaction("tok", { content: "done" }))
    end
  end
end
