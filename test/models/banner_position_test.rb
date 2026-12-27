# frozen_string_literal: true

require "test_helper"

# Where the banner sits on the profile (owner, 2026-12-27): what the browser sends is checked, a place belongs to one
# picture, and a screen nobody set has none.
class BannerPositionTest < ActiveSupport::TestCase
  PLACE = { "ratio" => 1.7778, "wide" => { "x" => 0.5, "y" => 0.61, "zoom" => 1 } }.freeze

  test "keeps the numbers of each screen that was set, and no other key" do
    sent = PLACE.merge("wide" => PLACE["wide"].merge("odd" => "x"), "other" => 1)

    assert_equal({ "ratio" => 1.7778, "wide" => { "x" => 0.5, "y" => 0.61, "zoom" => 1.0 } },
                 BannerPosition.read(sent.to_json))
  end

  test "numbers past their limits are brought back to them" do
    sent = { ratio: 90, phone: { x: -3, y: 7, zoom: 1e9 }, wide: { x: 0, y: 1, zoom: 0 } }

    assert_equal({ "ratio" => 10.0, "wide" => { "x" => 0.0, "y" => 1.0, "zoom" => 1.0 },
                   "phone" => { "x" => 0.0, "y" => 1.0, "zoom" => 3.0 } }, BannerPosition.read(sent.to_json))
  end

  test "what is not a place is none" do
    ["", nil, "{", "[]", "3", "null", '{"ratio":1}', { ratio: 1.5, wide: "x" }.to_json,
     { ratio: 1.5, wide: { x: "1;color:red", y: 1, zoom: 1 } }.to_json, { ratio: nil, wide: PLACE["wide"] }.to_json,
     { ratio: 1.5, wide: { x: 1, y: 1 } }.to_json, '{"ratio":1e999,"wide":{"x":[],"y":1,"zoom":1}}',
     "[" * 200, " " * 501].each do |sent|
      assert_nil BannerPosition.read(sent), sent.inspect
    end
  end

  test "a banner saved with a place keeps it; the next picture starts again" do
    user = users(:player_one)
    attach = -> { { io: file_fixture("cover2.jpg").open, filename: "b.jpg", content_type: "image/jpeg" } }
    assert_nil user.banner_place

    assert user.save_banner(file: attach.call, place: PLACE)
    user = User.find(user.id)
    assert user.banner_place.set?("wide")
    assert_not user.banner_place.set?("phone")
    assert_equal "--ratio:1.7778;--wide-x:0.5;--wide-y:0.61;--wide-zoom:1", user.banner_place.style

    user.update!(banner: attach.call)
    assert_nil User.find(user.id).banner_place
  end

  test "a place can be taken back or changed without a new picture" do
    user = users(:player_one)
    user.banner.attach(io: file_fixture("cover2.jpg").open, filename: "b.jpg", content_type: "image/jpeg")

    assert user.save_banner(place: PLACE)
    assert user.reload.banner_place
    assert user.save_banner(place: nil)
    assert_nil user.reload.banner_place
  end

  test "a deleted account keeps no place" do
    user = users(:player_one)
    user.save_banner(file: { io: file_fixture("cover2.jpg").open, filename: "b.jpg", content_type: "image/jpeg" },
                     place: PLACE)
    Accounts::Anonymize.call(user: user)

    assert_nil user.reload.banner_position
  end
end
