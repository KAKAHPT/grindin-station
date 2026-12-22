# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-08: /events ends with the circuits, after Leagues: the circuits of the events the page lists, as
# the /circuits cards, with a link to every circuit.
class EventsCircuitsTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @with_event = Circuit.create!(name: "Porto Circuit", event_organizer: @organizer)
    @empty = Circuit.create!(name: "Empty Circuit", event_organizer: @organizer)
    @event = Tournament.create!(name: "Circuit Cup", event_organizer: @organizer, state: :draft, circuit: @with_event,
                                start_time: 2.days.from_now, end_time: 3.days.from_now)
    @event.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
  end

  test "the circuits of the listed events come after the events, with a link to all circuits" do
    get events_path

    assert_select "[data-events-circuits]" do
      assert_select "[data-section-icon=circuits]"
      assert_select "a.circuit-card[href=?]", circuit_path(@with_event)
      assert_select "a.circuit-card[href=?]", circuit_path(@empty), count: 0
      assert_select "a[data-circuits-all][href=?]", circuits_path
    end
  end

  test "the filters apply: a search that leaves the event out leaves its circuit out" do
    get events_path(q: "nothing like it")
    assert_select "[data-events-circuits]", count: 0

    get events_path(q: "Circuit Cup")
    assert_select "[data-events-circuits] a.circuit-card", count: 1
  end

  test "no circuits on a page narrowed to tournaments or leagues" do
    get events_path(kind: "tournaments")
    assert_select "[data-events-circuits]", count: 0
  end

  test "two circuits or more slide on a phone like the event groups" do
    other = Tournament.create!(name: "Second Cup", event_organizer: @organizer, state: :draft, circuit: @empty,
                               start_time: 4.days.from_now, end_time: 5.days.from_now)
    other.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations

    get events_path
    assert_select "[data-events-circuits].ev-slide[data-controller~=autoslide]" do
      assert_select "[data-autoslide-target=track] a.circuit-card", count: 2
      # Owner on a phone, 2026-12-21: no dots and no See all under the row; the title's All circuits link stays.
      assert_select "[data-slide-dots], [data-slide-toggle]", count: 0
    end
  end
end
