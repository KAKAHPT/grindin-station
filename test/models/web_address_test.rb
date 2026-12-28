# frozen_string_literal: true

require "test_helper"

class WebAddressTest < ActiveSupport::TestCase
  test "an address as people type it gets https://" do
    { "instagram.com/loja" => "https://instagram.com/loja", " www.Loja.pt " => "https://www.Loja.pt",
      "loja.pt?a=1" => "https://loja.pt?a=1", "https://x.com/a" => "https://x.com/a", "http://x.com" => "http://x.com" }.each { |typed, kept| assert_equal kept, WebAddress.tidy(typed) }
    assert_nil WebAddress.tidy(" ")
  end

  test "what is not an address stays as it was, to be refused" do
    ["cedhpt", "javascript:alert(1)", "@loja", "loja pt", "a@b.pt", "ftp://x.com"].each do |typed|
      assert_equal typed, WebAddress.tidy(typed)
    end
  end

  test "a Discord invite is one address however it is typed" do
    ["discord.gg/abc-12", "http://discord.gg/abc-12", "https://www.discord.gg/abc-12/"].each do |typed|
      assert_equal "https://discord.gg/abc-12", WebAddress.discord(typed)
    end
    assert_equal "https://discord.gg/AbC", WebAddress.discord("Discord.gg/AbC")
    assert_equal "https://discord.com/invite/abc", WebAddress.discord("discord.com/invite/abc")
    assert_nil WebAddress.discord(" ")
  end
end
