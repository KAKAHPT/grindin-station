# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-09: "Um juiz nunca pode jogar no mesmo evento." Both directions, on create only, so an old
# overlap never blocks a running event.
class JudgeNeverPlaysTest < ActiveSupport::TestCase
  setup do
    @tournament = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                          state: :registration_open)
    @judge_user = User.create!(name: "Judge Player", email_address: "jp-#{SecureRandom.hex(3)}@example.com",
                               password: "password123")
  end

  test "a judge of the event cannot be entered as a player" do
    EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")
    entry = EventParticipant.new(event: @tournament, player: @judge_user.player, accepted_terms: true)

    assert_not entry.valid?
    assert entry.errors.of_kind?(:base, :judge_of_event)
  end

  test "a player of the event cannot be made judge, also dropped or on the waiting list" do
    [{}, { dropped: true }, { waitlisted: true, waitlist_position: 1 }].each do |state|
      entry = EventParticipant.create!({ event: @tournament, player: @judge_user.player, accepted_terms: true }
                                         .merge(state))
      staff = EventStaff.new(event: @tournament, user: @judge_user, role: "judge")

      assert_not staff.valid?, state.inspect
      assert staff.errors.of_kind?(:base, :plays_in_event)
      entry.delete
    end
  end

  test "a scorekeeper who plays is allowed; becoming judge later is refused" do
    EventParticipant.create!(event: @tournament, player: @judge_user.player, accepted_terms: true)
    staff = EventStaff.create!(event: @tournament, user: @judge_user, role: "scorekeeper")

    assert_not staff.update(role: "judge")
  end

  test "an old overlap does not block saving the entry or the staff row later" do
    entry = EventParticipant.create!(event: @tournament, player: @judge_user.player, accepted_terms: true)
    staff = EventStaff.new(event: @tournament, user: @judge_user, role: "judge")
    staff.save!(validate: false)

    assert entry.reload.update(dropped: true)
    assert staff.reload.update(updated_at: Time.current)
  end

  test "self-registration of a judge raises JudgeOfEvent" do
    EventStaff.create!(event: @tournament, user: @judge_user, role: "judge")

    assert_raises(Registrations::JudgeOfEvent) do
      Registrations::Enroll.call(event: @tournament, player: @judge_user.player)
    end
  end

  test "a guest entry is never checked" do
    assert EventParticipant.new(event: @tournament, player_name: "Guest Judge", accepted_terms: true).valid?
  end
end
