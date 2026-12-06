# frozen_string_literal: true

require "test_helper"

# /events ?players=: only events with at least that many players enrolled (owner, 2026-12-06).
class EventsSizeFilterTest < ActionDispatch::IntegrationTest
  setup do
    @organizer = event_organizers(:standard_organizer)
    @big = upcoming("Big Open", players: 21)
    @small = upcoming("Small Cup", players: 3)
  end

  test "players=20 lists only the events with 20 or more enrolled, with a chip to remove it" do
    get events_path(players: 20)

    assert_select "[data-upcoming-event=?]", @big.slug
    assert_select "[data-upcoming-event=?]", @small.slug, 0
    assert_select "[data-filter-bar] select[name=players] option[selected][value='20']"
    assert_select "[data-filter-chips]", text: /20\+ players/
  end

  test "dropped players and the waiting list do not count" do
    @big.event_participants.limit(2).each { |entry| entry.update_columns(dropped: true) } # rubocop:disable Rails/SkipsModelValidations

    get events_path(players: 20)

    assert_select "[data-upcoming-event=?]", @big.slug, 0
  end

  test "an unknown size is ignored and the select offers 20, 50 and 100" do
    get events_path(players: 7)

    assert_select "[data-upcoming-event=?]", @small.slug
    assert_select "[data-filter-bar] select[name=players] option", 4
    assert_select "[data-filter-chips]", 0
  end

  private

  def upcoming(name, players:)
    start = 1.day.from_now
    event = Tournament.create!(name: name, event_organizer: @organizer, state: :draft, start_time: start,
                               end_time: start + 1.day)
    event.update_column(:state, Tournament.states[:registration_open]) # rubocop:disable Rails/SkipsModelValidations
    players.times { |i| event.event_participants.create!(player_name: "#{name} #{i + 1}", accepted_terms: true) }
    event
  end
end
