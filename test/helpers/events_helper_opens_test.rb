# frozen_string_literal: true

require "test_helper"

# The header's state with an opening time (owner, 2026-12-17): "Opens …" while waiting; a full event says Sold out,
# also while it waits (owner, 2026-12-21: the Nationals, full by invitation, read "Opens 30 Jan, 08:00"); a full
# open-tables league in play keeps its own word as before.
class EventsHelperOpensTest < ActionView::TestCase
  tests EventsHelper
  include EventTicketHelper
  include TicketFootHelper

  def current_user = nil

  setup { @organizer = event_organizers(:standard_organizer) }

  test "a tournament waiting for its opening time says Opens, and Sold out once full" do
    tournament = TournamentBuilder.build(players: 3, organizer: @organizer, state: :registration_open)
    tournament.update!(maximum_participants: 4, registration_opens_at: 2.days.from_now,
                       start_time: 5.days.from_now, end_time: 6.days.from_now)

    assert play_state_line(tournament, nil, 3).start_with?("Opens "), play_state_line(tournament, nil, 3)
    assert play_state_line(tournament, nil, 4).start_with?("Sold out"), play_state_line(tournament, nil, 4)
    travel_to 3.days.from_now do
      assert play_state_line(tournament.reload, nil, 4).start_with?("Sold out")
    end
  end

  test "a full open-tables league in play keeps its own word, not Sold out" do
    league = LeagueBuilder.build(players: 3, organizer: @organizer)
    league.update!(maximum_participants: 3)

    assert_equal I18n.t("play.events.state.play"), play_state_line(league, nil, 3).split(" · ").first
  end

  test "an open-tables league in play waiting for its opening time keeps its own word, not Opens" do
    league = LeagueBuilder.build(players: 3, organizer: @organizer)
    league.update!(registration_opens_at: 2.days.from_now)

    assert league.registration_waiting?
    assert_equal I18n.t("play.events.state.play"), play_state_line(league, nil, 3).split(" · ").first
  end
end
