# frozen_string_literal: true

# The Near me filter of the lists of events, circuits and organizers: the place the browser gave (rounded to about a
# kilometre, in a cookie of an hour that near_me_controller.js writes, never in the address or the account) and how far
# to look (?near=). An event online, or whose address is not on the map, is not near anybody.
class NearMe
  COOKIE = :near_me
  DISTANCES = %w[25 50 100 250 any].freeze
  POINT = "ST_SetSRID(ST_MakePoint(?, ?), 4326)::geography" # lng, lat
  PLACE = /\A(-?\d{1,2}(?:\.\d{1,2})?)_(-?\d{1,3}(?:\.\d{1,2})?)\z/

  attr_reader :lat, :lng, :distance

  # Nil without a place and a distance that can be used.
  def self.read(place, distance)
    lat, lng = PLACE.match(place.to_s.scrub).to_a.drop(1).map(&:to_f)
    new(lat, lng, distance) if DISTANCES.include?(distance) && lat&.between?(-90, 90) && lng.between?(-180, 180)
  end

  def initialize(lat, lng, distance)
    @lat = lat
    @lng = lng
    @distance = distance
  end

  def any? = distance == "any"

  def within(events)
    known = events.where(online: false).where.not(location: nil)
    any? ? known : known.where("ST_DWithin(events.location, #{POINT}, ?)", lng, lat, distance.to_i * 1000)
  end

  def order(events) = events.order(Arel.sql("events.location <-> #{POINT}", lng, lat))

  # Whole kilometres to an event; nil when its place is not known.
  def km(event)
    return if event.online? || event.location.nil?

    (event.location.distance(event.location.factory.point(lng, lat)) / 1000).round
  end
end
