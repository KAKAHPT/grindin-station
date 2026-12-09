# frozen_string_literal: true

require "test_helper"

module Moxfield
  class ClientTest < ActiveSupport::TestCase
    URL = "https://api2.moxfield.com/v3/decks/all/jrEYWVwmNkmcu1ykoAIHBg"

    def fetch = with_env("MOXFIELD_USER_AGENT" => "MoxKey; test") { Client.fetch("jrEYWVwmNkmcu1ykoAIHBg") }

    # Owner, 2026-12-09: one request per call. Net::HTTP repeats a failed GET once by itself; ours never does, and the
    # request goes out only after the throttle's go (the connection is opened before it).
    test "the request goes out after the go, and Net::HTTP never repeats it" do
      order = []
      stub_request(:get, URL).to_return do
        order << :send
        { status: 200, body: file_fixture("moxfield/deck.json").read }
      end
      with_env("MOXFIELD_USER_AGENT" => "MoxKey; test") do
        Client.fetch("jrEYWVwmNkmcu1ykoAIHBg", before_send: -> { order << :go })
      end
      assert_equal %i[go send], order
      assert_equal 0, Client.new.send(:connection).max_retries
    end

    test "fetch turns a deck into a snapshot" do
      stub_request(:get, URL).with(headers: { "User-Agent" => "MoxKey; test" })
        .to_return(status: 200, body: file_fixture("moxfield/deck.json").read,
                   headers: { "Content-Type" => "application/json" })
      deck = fetch
      assert_equal "4CP", deck["name"]
      assert_equal "jrEYWVwmNkmcu1ykoAIHBg", deck["moxfield_id"]
      assert_equal "https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg", deck["url"]
      assert_equal ["Kraum, Ludevic's Opus", "Tymna the Weaver"], deck["commanders"]
      assert_equal 2, deck["commander_scryfall_ids"].size
      assert_equal "WUBR", deck["color_identity"]
      assert_equal 100, deck["card_count"]
      assert_equal(15, deck["cards"].select { |c| c["group"] == "Creature" }.sum { |c| c["quantity"] })
      assert_equal(25, deck["cards"].select { |c| c["group"] == "Land" }.sum { |c| c["quantity"] })
      assert_equal(31, deck["cards"].select { |c| c["group"] == "Instant" }.sum { |c| c["quantity"] })
      assert_equal [], deck["sideboard"]
      assert_equal "2026-08-14T16:00:40.227Z", deck["moxfield_updated_at"]
    end

    test "a 404 is unreadable" do
      stub_request(:get, URL).to_return(status: 404, body: { title: "Not Found", status: 404 }.to_json)
      assert_raises(Unreadable) { fetch }
    end

    test "an HTML 403, a 429, a 500 and a timeout are unavailable" do
      [[403, "<html>Attention Required!</html>"], [429, ""], [500, "oops"]].each do |status, body|
        stub_request(:get, URL).to_return(status: status, body: body)
        assert_raises(Unavailable) { fetch }
      end
      stub_request(:get, URL).to_timeout
      assert_raises(Unavailable) { fetch }
    end

    test "failures never carry the user agent" do
      stub_request(:get, URL).to_return(status: 403, body: "<html>MoxKey; test</html>")
      error = assert_raises(Unavailable) { fetch }
      assert_not_includes error.message, "MoxKey"
      stub_request(:get, URL).to_return(status: 404, body: "{}")
      error = assert_raises(Unreadable) { fetch }
      assert_not_includes error.message, "MoxKey"
    end

    test "an odd answer or a lost connection is unavailable" do
      stub_request(:get, URL).to_return(status: 200, body: "[1, 2]")
      assert_raises(Unavailable) { fetch }
      stub_request(:get, URL).to_return(status: 200, body: { boards: { mainboard: { cards: nil } } }.to_json)
      assert_raises(Unavailable) { fetch }
      [EOFError, Errno::EHOSTUNREACH, Errno::ETIMEDOUT].each do |error|
        stub_request(:get, URL).to_raise(error)
        assert_raises(Unavailable) { fetch }
      end
    end

    test "only scryfall ids shaped like a uuid are kept" do
      data = JSON.parse(file_fixture("moxfield/deck.json").read)
      data["boards"]["commanders"]["cards"].values.first["card"]["scryfall_id"] = "x);background:url(//evil.test/a"
      stub_request(:get, URL).to_return(status: 200, body: data.to_json)
      assert_equal 1, fetch["commander_scryfall_ids"].size
      assert(fetch["commander_scryfall_ids"].all? { |id| id.match?(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/) })
    end

    # My decks' card views (2026-12-09): each card keeps its picture id, mana value and cost from the same answer.
    test "each card keeps its scryfall id, mana value and mana cost" do
      stub_request(:get, URL).to_return(status: 200, body: cards_deck(
        { "name" => "Thassa's Oracle", "type_line" => "Creature — Merfolk Wizard", "cmc" => 2.0,
          "mana_cost" => "{U}{U}", "scryfall_id" => "726e8b29-13e9-4138-b6a9-d2a0d8188d1c" },
        { "name" => "Birgi, God of Storytelling // Harnfel, Horn of Bounty", "type_line" => "Legendary Creature",
          "cmc" => 3, "mana_cost" => nil, "card_faces" => [{ "mana_cost" => "{2}{R}" }, { "mana_cost" => "{4}{R}" }],
          "scryfall_id" => "1e3d2ea7-2a0c-4ae9-b0e4-9d6d2a1c1d0b" },
        { "name" => "Command Tower", "type_line" => "Land", "cmc" => 0, "mana_cost" => "",
          "scryfall_id" => "84b79453-bb88-4c23-8cdb-82ba57ea3bc5" },
        { "name" => "Odd", "type_line" => "Artifact", "cmc" => "lots", "mana_cost" => "{2}<script>{U/P}",
          "scryfall_id" => "nope" }
      ).to_json)
      cards = fetch["cards"].index_by { |card| card["name"] }
      oracle = cards["Thassa's Oracle"]
      assert_equal ["726e8b29-13e9-4138-b6a9-d2a0d8188d1c", 2, "{U}{U}"],
                   oracle.values_at("scryfall_id", "cmc", "mana_cost")
      assert_equal "{2}{R}", cards["Birgi, God of Storytelling // Harnfel, Horn of Bounty"]["mana_cost"]
      assert_equal [0, ""], cards["Command Tower"].values_at("cmc", "mana_cost")
      odd = cards["Odd"]
      assert_nil odd["scryfall_id"]
      assert_nil odd["cmc"]
      assert_equal "{2}{U/P}", odd["mana_cost"]
    end

    private

    def cards_deck(*cards)
      entries = cards.each_with_index.to_h { |card, i| ["c#{i}", { "quantity" => 1, "card" => card }] }
      { "name" => "T", "colorIdentity" => %w[U R],
        "boards" => { "mainboard" => { "cards" => entries }, "commanders" => { "cards" => {} } } }
    end
  end
end
