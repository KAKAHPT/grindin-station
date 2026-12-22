# frozen_string_literal: true

# An event's hours are its own place's (owner, 2026-12-22): what is typed is read in the event's time zone and what is
# read comes back in it, so every date, hour and day printed from the event is local. The database keeps the instant.
# Never call a bare .in_time_zone on one of these: it goes back to the site's zone.
module EventTimes
  extend ActiveSupport::Concern

  TYPED = %w[start_time end_time registration_opens_at].freeze
  LOCAL = [*TYPED, "road_due_at", "road_auto_given_at"].freeze
  # The season in SQL, as start_time.year in Ruby: the year where the event is.
  SEASON_SQL = "EXTRACT(YEAR FROM events.start_time AT TIME ZONE 'UTC' AT TIME ZONE events.time_zone)::integer"

  LOCAL.each { |name| define_method(name) { super()&.in_time_zone(local_zone) } }

  TYPED.each do |name|
    define_method(:"#{name}=") { |value| super(value.is_a?(String) ? typed_time(value) : value) }
  end

  included do
    validates :time_zone, inclusion: { in: ->(_) { EventZone.all } }, if: :will_save_change_to_time_zone?
  end

  # The site's when the system's list no longer has the event's.
  def local_zone = Time.find_zone(time_zone) || Time.zone_default

  def site_zone? = time_zone == EventZone::SITE

  # The zone before the hours typed in it, whatever order the form sent them in.
  def assign_attributes(attributes)
    zone = attributes[:time_zone] || attributes["time_zone"] if attributes.respond_to?(:each_pair)
    self.time_zone = zone if zone.present?
    super
  end

  # Rails' own alias would skip the method above.
  alias attributes= assign_attributes

  private

  # A text that is no date reads as blank, as Rails' own reading of it.
  def typed_time(text)
    local_zone.parse(text)
  rescue ArgumentError
    nil
  end
end
