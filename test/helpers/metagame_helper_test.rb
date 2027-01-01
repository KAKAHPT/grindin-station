# frozen_string_literal: true

require "test_helper"

class MetagameHelperTest < ActionView::TestCase
  test "a phone's short name is what players say" do
    { "Kraum, Ludevic's Opus / Tymna the Weaver" => "Kraum / Tymna",
      "Krark, the Thumbless / Sakashima of a Thousand Faces" => "Krark / Sakashima",
      "Malcolm, Keen-Eyed Navigator / Vial Smasher the Fierce" => "Malcolm / Vial Smasher",
      "Agent of the Iron Throne" => "Agent of the Iron Throne", "The Gitrog Monster" => "The Gitrog Monster",
      "Kinnan" => "Kinnan" }.each { |name, short| assert_equal short, metagame_short(name) }
  end
end
