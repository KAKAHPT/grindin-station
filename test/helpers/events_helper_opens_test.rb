# frozen_string_literal: true

require "test_helper"

# The header eyebrow with an opening time (owner, 2026-12-17): "Opens …" while waiting, never "Sold out" then; once
# open a full event says Sold out as before; a full open-tables league in play keeps its own word as before.
class EventsHelperOpensTest < ActionView::TestCase
  tests EventsHelper

  setup { @organizer = event_organizers(:standard_organizer) }

  test "a full tournament waiting for its opening time says Opens, then Sold out once open" do
    tournament = TournamentBuilder.build(players: 3, organizer: @organizer, state: :registration_open)
    tournament.update!(maximum_participants: 3, registration_opens_at: 2.days.from_now,
                       start_time: 5.days.from_now, end_time: 6.days.from_now)

    eyebrow = play_eyebrow(tournament, nil, 3)
    assert eyebrow.start_with?("Opens "), eyebrow
    assert_not_includes eyebrow, "Sold out"

    travel_to 3.days.from_now do
      assert play_eyebrow(tournament.reload, nil, 3).start_with?("Sold out")
    end
  end

  test "a full open-tables league in play keeps its own word, not Sold out" do
    league = LeagueBuilder.build(players: 3, organizer: @organizer)
    league.update!(maximum_participants: 3)

    assert_equal I18n.t("play.events.state.play"), play_eyebrow(league, nil, 3).split(" · ").first
  end

  test "an open-tables league in play waiting for its opening time keeps its own word, not Opens" do
    league = LeagueBuilder.build(players: 3, organizer: @organizer)
    league.update!(registration_opens_at: 2.days.from_now)

    assert league.registration_waiting?
    assert_equal I18n.t("play.events.state.play"), play_eyebrow(league, nil, 3).split(" · ").first
  end
end
