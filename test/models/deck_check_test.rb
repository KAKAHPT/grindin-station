# frozen_string_literal: true

require "test_helper"

class DeckCheckTest < ActiveSupport::TestCase
  setup do
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @participant = @event.event_participants.first
    @judge = users(:organizer_user)
  end

  test "an all-good check needs no text" do
    check = DeckCheck.create!(event: @event, user: @judge, event_participant: @participant, outcome: "ok")

    assert check.ok?
    assert_includes @participant.deck_checks, check
  end

  test "a problem needs to say what was wrong" do
    check = DeckCheck.new(event: @event, user: @judge, event_participant: @participant, outcome: "problem")
    assert_not check.valid?

    check.body = "99 cards: one Island missing."
    assert check.valid?
    assert check.problem?
  end

  test "only the two outcomes, and only players of the event" do
    assert_not DeckCheck.new(event: @event, user: @judge, event_participant: @participant, outcome: "maybe").valid?
    other = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    assert_not DeckCheck.new(event: @event, user: @judge, event_participant: other.event_participants.first,
                             outcome: "ok").valid?
  end
end
