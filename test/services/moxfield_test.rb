# frozen_string_literal: true

require "test_helper"

class MoxfieldTest < ActiveSupport::TestCase
  test "public_id reads a Moxfield link" do
    assert_equal "jrEYWVwmNkmcu1ykoAIHBg", Moxfield.public_id("https://moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg")
    assert_equal "jrEYWVwmNkmcu1ykoAIHBg", Moxfield.public_id("moxfield.com/decks/jrEYWVwmNkmcu1ykoAIHBg/")
    assert_equal "Abc_-9", Moxfield.public_id("https://www.moxfield.com/decks/Abc_-9?tab=stats")
    assert_nil Moxfield.public_id("https://x.com/decks/a")
    assert_nil Moxfield.public_id("Kraum / Tymna")
    assert_nil Moxfield.public_id(nil)
  end

  test "deck_url is the public deck page" do
    assert_equal "https://moxfield.com/decks/abc", Moxfield.deck_url("abc")
  end

  test "enabled only with a user agent" do
    with_env("MOXFIELD_USER_AGENT" => nil) { assert_not Moxfield.enabled? }
    with_env("MOXFIELD_USER_AGENT" => "  ") { assert_not Moxfield.enabled? }
    with_env("MOXFIELD_USER_AGENT" => "MoxKey; test") do
      assert Moxfield.enabled?
      assert_equal "MoxKey; test", Moxfield.user_agent
    end
  end

  test "interval is 4 s on staging, 2 s in production, 0 in test" do
    assert_equal 0, Moxfield.interval
    with_env("GS_STAGING" => nil) { assert_equal 2, Moxfield.live_interval }
    with_env("GS_STAGING" => "1") { assert_equal 4, Moxfield.live_interval }
  end
end
