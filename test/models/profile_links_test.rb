# frozen_string_literal: true

require "test_helper"

# Where else a player is: a name or a pasted link, kept as the address of that profile and nothing else.
class ProfileLinksTest < ActiveSupport::TestCase
  KEPT = {
    "moxfield" => {
      "clara-barker" => "https://moxfield.com/users/clara-barker",
      " @Clara_Barker " => "https://moxfield.com/users/Clara_Barker",
      "moxfield.com/users/clara" => "https://moxfield.com/users/clara",
      "https://www.moxfield.com/users/clara/?tab=decks" => "https://moxfield.com/users/clara"
    },
    "x" => {
      "@clara" => "https://x.com/clara",
      "@reels" => "https://x.com/reels",
      "https://twitter.com/clara" => "https://x.com/clara",
      "http://mobile.twitter.com/clara/" => "https://x.com/clara",
      "https://x.com/clara?s=21&t=abc" => "https://x.com/clara"
    },
    "youtube" => {
      "clara.plays" => "https://www.youtube.com/@clara.plays",
      "https://youtube.com/@clara?si=abc" => "https://www.youtube.com/@clara",
      "https://m.youtube.com/@clara/videos" => "https://www.youtube.com/@clara",
      "youtube.com/channel/UCabc_-1" => "https://www.youtube.com/channel/UCabc_-1",
      "youtube.com/c/Clara" => "https://www.youtube.com/c/Clara",
      "@Joãozinho" => "https://www.youtube.com/@Jo%C3%A3ozinho",
      "https://www.youtube.com/@Joãozinho" => "https://www.youtube.com/@Jo%C3%A3ozinho",
      "https://www.youtube.com/@Jo%C3%A3ozinho" => "https://www.youtube.com/@Jo%C3%A3ozinho"
    },
    "instagram" => {
      "clara.barker" => "https://www.instagram.com/clara.barker",
      "home" => "https://www.instagram.com/home",
      "@clara.com" => "https://www.instagram.com/clara.com",
      "Instagram.com/clara.barker/?igsh=abc" => "https://www.instagram.com/clara.barker"
    }
  }.freeze

  REFUSED = {
    "moxfield" => ["https://moxfield.com/decks/abc123", "https://moxfield.com", "https://example.com/users/clara",
                   "https://moxfield.com.example.com/users/clara", "https://moxfield.com@example.com/users/clara",
                   "two words", "..", "moxfield.com"],
    "x" => ["https://x.com/clara/status/1", "javascript:alert(1)", "https://example.com/?x.com/clara", "a" * 16,
            "https://x.com/home", "x.com/i"],
    "youtube" => ["https://www.youtube.com/watch?v=abc", "https://youtu.be/abc", "youtube.com", ".."],
    "instagram" => ["https://www.instagram.com/p/abc", "https://instagram.com/", "clara/barker", "..",
                    "https://www.instagram.com/explore/", "www.instagram.com",
                    "https://instagram.com/clara\nhttps://example.com"]
  }.freeze

  setup { @user = users(:player_one) }

  KEPT.each do |key, texts|
    texts.each do |typed, address|
      test "#{key}: #{typed.inspect} is kept as the profile's address, and stays when saved again" do
        @user.update!(links: { key => typed })
        assert_equal({ key => address }, @user.reload.links)

        @user.update!(links: @user.links)
        assert_equal({ key => address }, @user.reload.links)
      end
    end
  end

  REFUSED.each do |key, texts|
    texts.each do |typed|
      test "#{key}: #{typed.inspect} is refused, naming the network" do
        @user.links = { key => typed }

        assert_not @user.valid?
        assert_match ProfileLinks::NETWORKS.fetch(key).label, @user.errors.full_messages.sole
      end
    end
  end

  test "blank fields and unknown networks are not kept, and the order is always the same" do
    @user.update!(links: { "instagram" => "clara", "x" => " ", "myspace" => "clara", "moxfield" => "clara" })

    assert_equal %w[moxfield instagram], @user.reload.link_list.map(&:first)
    assert_equal %w[instagram moxfield], @user.links.keys.sort
  end

  test "an account without links has none" do
    assert_empty users(:player_two).link_list
  end
end
