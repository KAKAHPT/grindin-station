# frozen_string_literal: true

require "test_helper"

# Dismiss all on one kind of What happened clears every line of that kind, also the ones past SHOWN, so none moves up
# in their place (owner, 2026-12-16): OrganizerActivity#keys_of.
class OrganizerActivityKeysTest < ActiveSupport::TestCase
  setup do
    # An organizer of their own, so the fixtures' events stay out of the lists.
    @organizer = EventOrganizer.create!(user: users(:player_two))
    @tournament = TournamentBuilder.build(players: 8, organizer: @organizer, state: :swiss)
  end

  test "every line of a kind, also the ones past SHOWN, and none of the others" do
    round = @tournament.rounds.create!(type: SwissRound, number: 1)
    round.update_columns(started_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    others =
      Array.new(OrganizerActivity::SHOWN + 2) do
        TournamentBuilder.build(players: 1, organizer: @organizer, state: :registration_open)
      end
    activity = OrganizerActivity.new(users(:player_two))

    keys = activity.keys_of(:players)

    assert_equal OrganizerActivity::SHOWN + 3, keys.size
    assert_includes keys, OrganizerActivity.key(:registered, others.first.id, nil)
    assert_equal [OrganizerActivity.key(:round_started, @tournament.id, 1)], activity.keys_of(:rounds)
  end
end
