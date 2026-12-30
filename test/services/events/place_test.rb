# frozen_string_literal: true

require "test_helper"

module Events
  # The place of an event on the map: the address as written, else less and less of it, down to the town.
  class PlaceTest < ActiveSupport::TestCase
    def answer(query, *found, country: "pt")
      stub_request(:get, "https://nominatim.openstreetmap.org/search")
        .with(query: { "limit" => "1", "format" => "jsonv2", "q" => query, "countrycodes" => country }.compact)
        .to_return(status: 200, body: JSON.generate(found))
    end

    def town(lat, lng, kind = "city") = { "lat" => lat, "lon" => lng, "addresstype" => kind }

    def place(address, country = "PT") = Place.new(address, country, pause: 0).point

    test "a shop the map does not know is put in its town" do
      answer("Loja X, Rua Y 5, Porto")
      answer("Loja X, Rua Y 5, Porto", country: nil)
      answer("Rua Y 5, Porto")
      answer("Porto", town("41.14", "-8.61"))

      point = place("Loja X, Rua Y 5, Porto")

      assert_equal [41.14, -8.61], [point.y, point.x]
    end

    test "the first answer wins" do
      whole = answer("Rua Y 5, Porto", town("41.2", "-8.6", "house"))

      assert_equal 41.2, place("Rua Y 5, Porto").y
      assert_requested whole, times: 1
    end

    test "a street with no town after it could be in any town, so it is no place" do
      answer("Loja X, Rua Y")
      answer("Loja X, Rua Y", country: nil)
      answer("Rua Y", town("38.7", "-9.1", "residential"))

      assert_nil place("Loja X, Rua Y")
    end

    test "an event played online has no place, and nobody is asked" do
      ["Online", "Discord (SpellTable)", "webcam"].each { |address| assert_nil place(address) }
      assert_not_requested :get, /nominatim/
    end

    test "an answer that is no list of places says the service is not there" do
      [[429, "slow down"], [200, "<html>"], [200, '{"error":"no"}']].each do |status, body|
        stub_request(:get, /nominatim/).to_return(status: status, body: body)
        assert_raises(Place::Unavailable, "#{status} #{body}") { place("Porto") }
      end
      stub_request(:get, /nominatim/).to_timeout
      assert_raises(Place::Unavailable) { place("Porto") }
    end

    test "a whole country or region is no place" do
      answer("Loja X, Portugal")
      answer("Portugal", town("39.6", "-8.1", "country"))
      answer("Loja X, Portugal", country: nil)

      assert_nil place("Loja X, Portugal")
    end

    test "when the event's country is not where the address is, the whole address is looked for everywhere" do
      answer("Calle Z 1, Toledo")
      answer("Calle Z 1, Toledo", town("39.8", "-4.0", "house"), country: nil)
      small = answer("Toledo", town("38.6", "-28.1", "hamlet"))

      assert_equal 39.8, place("Calle Z 1, Toledo").y
      assert_not_requested small
    end

    test "a very long address asks at most five times, and an empty one never" do
      asked = stub_request(:get, /nominatim/).to_return(status: 200, body: "[]")

      assert_nil place("a, b, c, d, e, f, g")
      assert_requested asked, times: 5
      assert_nil place(" , ")
      assert_nil place(nil)
      assert_requested asked, times: 5
    end
  end
end
