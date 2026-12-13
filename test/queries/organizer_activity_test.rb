# frozen_string_literal: true

require "test_helper"

# What happened in the events someone runs or works, over the last day (owner, 2026-12-13): registrations, the
# waiting list, drops, rounds started and closed, tables reported; newest first. Read only, from the events' own rows.
class OrganizerActivityTest < ActiveSupport::TestCase
  setup do
    # An organizer of their own, so the fixtures' events stay out of the counts.
    @user = users(:player_two)
    @organizer = EventOrganizer.create!(user: @user)
    @tournament = TournamentBuilder.build(players: 8, organizer: @organizer, state: :swiss)
    travel_to 3.days.ago do
      @old = TournamentBuilder.build(players: 4, organizer: @organizer, state: :registration_open)
    end
  end

  test "registrations of the last day, one line per event with the count and the latest time" do
    item = activity.items.find { |i| i.kind == :registered }

    assert_equal @tournament, item.event
    assert_equal 8, item.count
    assert_in_delta @tournament.event_participants.maximum(:created_at), item.at, 1
    assert_nil(activity.items.find { |i| i.event == @old })
  end

  test "the waiting list and drops are lines of their own" do
    entries = @tournament.event_participants.order(:created_at).to_a
    entries[0].update_columns(waitlisted: true, waitlist_position: 1) # rubocop:disable Rails/SkipsModelValidations
    entries[1].update_columns(dropped: true, dropped_at: 5.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    entries[2].update_columns(dropped: true, dropped_at: 2.days.ago) # rubocop:disable Rails/SkipsModelValidations
    kinds = activity.items.to_h { |i| [i.kind, i.count] }

    assert_equal 7, kinds[:registered]
    assert_equal 1, kinds[:waitlisted]
    assert_equal 1, kinds[:dropped]
  end

  test "a round started, its tables reported and the round closed, newest first" do
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update_columns(started_at: 30.minutes.ago) # rubocop:disable Rails/SkipsModelValidations
    TournamentBuilder.play_round!(@tournament, winners: { 1 => 0, 2 => :draw })
    items = activity.items

    started = items.find { |i| i.kind == :round_started }
    reported = items.find { |i| i.kind == :results }
    closed = items.find { |i| i.kind == :round_closed }
    assert_equal 1, started.round
    assert_equal 2, reported.count
    assert_equal 1, reported.round
    assert_equal 1, closed.round
    assert_equal items.sort_by(&:at).reverse.map(&:kind), items.map(&:kind)
  end

  test "another organizer's events are not in it" do
    someone = EventOrganizer.create!(user: users(:player_one))
    other = TournamentBuilder.build(players: 4, organizer: someone, state: :registration_open)

    assert_nil(activity.items.find { |i| i.event == other })
  end

  test "the counters: live now, registrations today, events this month" do
    counters = activity.counters

    assert_equal 1, counters[:live]
    assert_equal 8, counters[:registrations]
    assert_equal 2, counters[:this_month]
  end

  test "at most SHOWN lines" do
    (OrganizerActivity::SHOWN + 2).times do
      TournamentBuilder.build(players: 1, organizer: @organizer, state: :registration_open)
    end

    assert_equal OrganizerActivity::SHOWN, activity.items.size
  end

  private

  def activity = OrganizerActivity.new(@user)
end
