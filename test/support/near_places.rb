# frozen_string_literal: true

# Events at a place on the map, and a visitor in Lisbon, for the Near me filter.
module NearPlaces
  TOWNS = { "Lisboa" => [38.72, -9.14], "Setúbal" => [38.52, -8.89], "Coimbra" => [40.21, -8.43],
            "Porto" => [41.15, -8.61], "Madrid" => [40.42, -3.70] }.freeze

  def point(town)
    lat, lng = TOWNS.fetch(town)
    RGeo::Geographic.spherical_factory(srid: 4326).point(lng, lat)
  end

  def event_in(town, name, type: Tournament, starts: 5.days.from_now, **settings)
    settings.reverse_merge!(event_organizer: settings.delete(:organizer) || event_organizers(:standard_organizer),
                            state: "registration_open", start_time: starts, end_time: starts + 8.hours)
    event = type.create!(name: name, address: town && "Loja, #{town}", **settings)
    event.update_columns(location: town && point(town)) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  def in_lisbon = cookies[:near_me] = "38.72_-9.14"
end
