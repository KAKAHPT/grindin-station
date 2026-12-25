# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-21: the Nationals (full by invitation, registration opening on the day at 08:00) read "Opens 30 Jan,
# 08:00" on their tickets. A full event reads Sold out; a player in it reads when check-in opens.
class TicketCheckInLineTest < ActionView::TestCase
  include EventTicketHelper
  include TicketFootHelper
  include EventsHelper

  def current_user = nil

  setup do
    @organizer = event_organizers(:standard_organizer)
    @tournament = TournamentBuilder.build(players: 3, organizer: @organizer, state: :registration_open)
    @tournament.update!(maximum_participants: 3, registration_opens_at: 2.days.from_now, self_check_in_enabled: true,
                        start_time: 5.days.from_now.change(hour: 10), end_time: 6.days.from_now)
    @player = @tournament.event_participants.first.player
  end

  test "a visitor reads Sold out on a full event waiting for its opening time" do
    line = ticket_state_line(@tournament, true)

    assert_includes line, I18n.t("play.events.state.sold_out")
    assert_includes line, 'data-state-line="sold_out"'
  end

  test "a player in the event reads when check-in opens" do
    @viewer_registrations = { @tournament.id => false }
    line = ticket_state_line(@tournament, true)

    at = I18n.l(@tournament.check_in_opens_at, format: "%-d %b, %H:%M")
    assert_includes line, I18n.t("play.events.state.check_in_opens", at: at)
    assert_includes line, 'data-state-line="check_in"'
  end

  test "a player on the waiting list, or with check-in at the desk, does not" do
    @viewer_registrations = { @tournament.id => true }
    assert_includes ticket_state_line(@tournament, true), 'data-state-line="sold_out"'

    @viewer_registrations = { @tournament.id => false }
    @tournament.update!(self_check_in_enabled: false)
    assert_includes ticket_state_line(@tournament, true), 'data-state-line="sold_out"'
  end

  test "the event page's header says it to the player too" do
    @viewer_registrations = { @tournament.id => false }

    assert play_state_line(@tournament, nil, 3).start_with?("Check-in opens "), play_state_line(@tournament, nil, 3)
  end

  test "once check-in has opened the line goes back to the event's state" do
    @viewer_registrations = { @tournament.id => false }

    travel_to @tournament.check_in_opens_at + 1.minute do
      assert_not_includes ticket_state_line(@tournament.reload, true), 'data-state-line="check_in"'
    end
  end
end
