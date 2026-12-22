# frozen_string_literal: true

# The time zones an event may be in, by country (owner, 2026-12-22).
module EventZone
  SITE = "Europe/Lisbon"
  # Where the zone list puts another zone before the one most of the country lives in.
  MAIN = { "AU" => "Australia/Sydney", "BR" => "America/Sao_Paulo", "CA" => "America/Toronto",
           "RU" => "Europe/Moscow", "UA" => "Europe/Kyiv" }.freeze

  extend self

  def all = @all ||= by_country.values.flatten.uniq.sort.freeze

  # A country's own zones; none for a blank or unknown country, nor for the few without any in the list (Kosovo).
  def of(country) = by_country.fetch(country.to_s.upcase, [])

  # The zone an event in this country starts with.
  def main(country) = MAIN[country.to_s.upcase] || of(country).first || SITE

  # { zone => the countries it is the main one of }, for the form's Country field to move the zone.
  def mains = @mains ||= Event.country_codes.reject { |code| of(code).empty? }.group_by { |code| main(code) }.freeze

  private

  # The system's zone.tab: country, coordinates, zone. Read here because the gem prefers the newer zone1970.tab where
  # there is one (the server), which gives several countries a neighbour's city: an event in Utrecht read "Brussels".
  def by_country
    @by_country ||= File.readlines(File.join(TZInfo::DataSource.get.zoneinfo_dir, "zone.tab"), chomp: true)
      .reject { |line| line.start_with?("#") }.map { |line| line.split("\t") }
      .group_by(&:first).transform_values { |rows| rows.map(&:third) }.freeze
  end
end
