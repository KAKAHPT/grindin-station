# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-07: /events shows up to 10 featured events (it was 6), the soonest first.
class FeaturedLimitTest < ActionDispatch::IntegrationTest
  test "events shows up to ten featured events, the soonest first" do
    Event.update_all(featured: false) # rubocop:disable Rails/SkipsModelValidations
    events =
      Array.new(11) do |index|
        starts = (index + 1).days.from_now
        event = Tournament.create!(name: "Star #{index}", event_organizer: event_organizers(:standard_organizer),
                                   state: :draft, start_time: starts, end_time: starts + 1.day)
        event.update_columns(state: Tournament.states[:registration_open], featured: true) # rubocop:disable Rails/SkipsModelValidations
        event
      end

    get events_path

    shown = css_select("[data-featured-strip] [data-featured-event]").pluck("data-featured-event").uniq
    assert_equal events.first(10).map(&:slug), shown
  end
end
