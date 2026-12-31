# frozen_string_literal: true

module Organizers
  # The orders of /organizers over the list by name, which also settles the ties: most events (the one it opens on),
  # the soonest event still to start (then those with one being played or with no date yet, then none), country, and
  # the nearest event.
  class Order
    SORTS = %w[events name next country near].freeze

    # counts and nearest (km): by organizer id; next_events: the event each card shows.
    def initialize(sort, counts:, next_events:, nearest:, country_name:)
      @sort = sort
      @counts = counts
      @next_events = next_events
      @nearest = nearest
      @country_name = country_name
    end

    def call(organizers)
      return organizers if @sort == "name"

      organizers.sort_by.with_index { |organizer, index| [*key(organizer), index] }
    end

    private

    def key(organizer)
      case @sort
      when "events" then [-@counts.fetch(organizer.id, 0)]
      when "next" then soonest(@next_events[organizer.id])
      when "country" then in_country(organizer.user.country)
      when "near" then [@nearest.fetch(organizer.id, Float::INFINITY)]
      end
    end

    def soonest(event)
      return [2, 0] unless event

      [event.start_time.future? && !event.date_tba ? 0 : 1, event.start_time.to_i]
    end

    def in_country(code) = code ? [0, I18n.transliterate(@country_name.call(code))] : [1, ""]
  end
end
