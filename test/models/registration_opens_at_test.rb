# frozen_string_literal: true

require "test_helper"

# Registration opens at a set time (owner, 2026-12-17): the event shows in Registration open, nobody registers or joins
# the waiting list before that moment, and from it on the same check lets people in (no job, no state change).
class RegistrationOpensAtTest < ActiveSupport::TestCase
  setup do
    @tournament = events(:medium_tournament)
    @opens = 2.days.from_now.change(sec: 0)
  end

  test "without an opening time an open tournament takes registrations as before" do
    assert_nil @tournament.registration_opens_at
    assert_not_predicate @tournament, :registration_waiting?
    assert_predicate @tournament, :accepts_registrations?
  end

  test "an open tournament waits until its opening time, then takes registrations by itself" do
    @tournament.update!(registration_opens_at: @opens)

    assert_predicate @tournament, :registration_waiting?
    assert_not_predicate @tournament, :accepts_registrations?

    travel_to(@opens) do
      assert_not_predicate @tournament, :registration_waiting?
      assert_predicate @tournament, :accepts_registrations?
    end
  end

  test "an opening time already past changes nothing" do
    @tournament.update_column(:registration_opens_at, 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations

    assert_not_predicate @tournament, :registration_waiting?
    assert_predicate @tournament, :accepts_registrations?
  end

  test "only Registration open waits: a draft or a closed registration stays what it is" do
    draft = events(:small_tournament)
    draft.update!(registration_opens_at: @opens)
    assert_not_predicate draft, :registration_waiting?
    assert_not_predicate draft, :accepts_registrations?

    @tournament.update!(registration_opens_at: @opens, state: :registration_closed)
    assert_not_predicate @tournament, :registration_waiting?
    assert_not_predicate @tournament, :accepts_registrations?
  end

  test "the opening time falls before the event ends" do
    @tournament.registration_opens_at = @tournament.end_time
    assert_not @tournament.valid?
    assert @tournament.errors.added?(:registration_opens_at, :after_end)

    @tournament.registration_opens_at = @tournament.end_time - 1.minute
    assert_predicate @tournament, :valid?
  end

  test "a league waits too, in Registration open and while its open tables take players in play" do
    league = LeagueBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                 state: :registration_open)
    league.update!(registration_opens_at: @opens)
    assert_predicate league, :registration_waiting?
    assert_not_predicate league, :accepts_registrations?

    league.update_column(:state, League.states.fetch("play")) # rubocop:disable Rails/SkipsModelValidations
    assert_predicate league, :registration_waiting?
    assert_not_predicate league, :accepts_registrations?

    travel_to(@opens) { assert_predicate league, :accepts_registrations? }
  end

  test "signing up before the opening time is refused as not open yet, also for the waiting list" do
    @tournament.update!(registration_opens_at: @opens, waitlist_enabled: true)
    player = players(:player_seventeen)

    assert_raises(Registrations::NotYetOpen) { Registrations::Enroll.call(event: @tournament, player: player) }

    travel_to(@opens) do
      assert_difference -> { @tournament.event_participants.count }, 1 do
        Registrations::Enroll.call(event: @tournament, player: player)
      end
    end
  end
end
