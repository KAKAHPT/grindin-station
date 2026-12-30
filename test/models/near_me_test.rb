# frozen_string_literal: true

require "test_helper"
require "support/near_places"

class NearMeTest < ActiveSupport::TestCase
  include NearPlaces

  test "reads the place the browser gave and one of the distances, and nothing else" do
    near = NearMe.read("38.72_-9.14", "50")
    assert_equal [38.72, -9.14, "50"], [near.lat, near.lng, near.distance]

    [[nil, "50"], ["38.72_-9.14", nil], ["38.72_-9.14", "51"], ["", "50"], ["a_b", "50"], ["91_0", "50"],
     ["0_181", "50"], ["38.72_-9.14; x", "50"], ["38.72\n_1", "50"], ["\xff_1", "50"],
     ["38.72_-9.14", { "x" => "50" }]].each do |place, distance|
      assert_nil NearMe.read(place, distance), [place, distance].inspect
    end
  end

  test "keeps the events within the distance, at a known place and not online, nearest first" do
    porto = event_in("Porto", "Porto Cup")
    lisboa = event_in("Lisboa", "Lisboa Cup")
    setubal = event_in("Setúbal", "Setúbal Cup")
    nowhere = event_in(nil, "Nowhere Cup")
    online = event_in("Lisboa", "Online League", type: League, online: true, registration_mode: "site")
    all = Event.where(id: [porto, lisboa, setubal, nowhere, online])

    within =
      lambda do |distance|
        near = NearMe.read("38.72_-9.14", distance)
        near.order(near.within(all)).map(&:name)
      end

    assert_equal ["Lisboa Cup"], within.call("25")
    assert_equal ["Lisboa Cup", "Setúbal Cup"], within.call("50")
    assert_equal ["Lisboa Cup", "Setúbal Cup", "Porto Cup"], within.call("any")
  end

  test "the distance to an event, in whole kilometres" do
    near = NearMe.read("38.72_-9.14", "any")

    assert_equal 0, near.km(event_in("Lisboa", "Lisboa Cup"))
    assert_in_delta 274, near.km(event_in("Porto", "Porto Cup")), 3
    assert_nil near.km(event_in(nil, "Nowhere Cup"))
    assert_nil near.km(event_in("Lisboa", "Online League", type: League, online: true, registration_mode: "site"))
  end
end
