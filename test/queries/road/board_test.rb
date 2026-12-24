# frozen_string_literal: true

require "test_helper"

module Road
  # What the Road to Euro page reads (owner, 2026-12-16): the qualifiers to come and played, the figures, the champion
  # commanders, the latest holders and the qualified players.
  class BoardTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
    setup { travel_to Time.zone.local(2026, 12, 16, 12, 0) }

    test "upcoming soonest first with TBA last; played newest first, a past unfinished one among them" do
      later = qualifier(:registration_open, days: 10)
      soon = qualifier(:registration_open, days: 3)
      tba = qualifier(:registration_open, days: 1)
      tba.update_columns(date_tba: true) # rubocop:disable Rails/SkipsModelValidations
      old = qualifier(:finished, days: -5)
      past = qualifier(:registration_closed, days: -2)
      recent = qualifier(:finished, days: -1)

      board = Board.new
      assert_equal [soon, later, tba].map(&:id), board.upcoming.map(&:id)
      assert_equal [recent, past, old].map(&:id), board.played.map(&:id)
      assert_nil board.winner(past)
      assert_equal recent.event_participants.find_by(final_position: 1), board.winner(recent)
    end

    test "a qualifier still being played after its last day stays with the upcoming ones" do
      playing = qualifier(:single_elimination, days: -1, tickets: 2)

      board = Board.new
      assert_equal [playing.id], board.upcoming.map(&:id)
      assert_empty board.played
      assert_equal 1, board.figures[:to_play]
      assert_equal 0, board.figures[:to_give]
    end

    test "taken off, draft, canceled and 1v1 tournaments count nowhere" do
      counted = qualifier(:finished, days: -1, tickets: 2)
      qualifier(:finished, days: -1).update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations
      qualifier(:draft, days: 4)
      qualifier(:canceled, days: 4)
      hold(counted, 1)

      board = Board.new
      assert_equal [counted.id], board.played.map(&:id)
      assert_empty board.upcoming
      assert_equal({ events: 1, to_play: 0, tickets: 2, given: 1, to_give: 1, qualified: 1 },
                   board.figures)
    end

    test "the figures add up; a player holding two tickets is one person; only played events have tickets to give" do
      first = qualifier(:finished, days: -3, tickets: 2)
      second = qualifier(:finished, days: -1, tickets: 3)
      qualifier(:registration_open, days: 5, tickets: 4)
      hold(first, 1)
      hold(first, 2)
      again = second.event_participants.create!(player: first.road_tickets.first.event_participant.player,
                                                accepted_terms: true)
      second.road_tickets.create!(event_participant: again, number: 1)

      assert_equal({ events: 3, to_play: 1, tickets: 9, given: 3, to_give: 2, qualified: 2 },
                   Board.new.figures)
    end

    test "the country filter narrows the events and the qualified players, never the figures" do
      pt = qualifier(:finished, days: -1)
      qualifier(:finished, days: -2).update_columns(country: "ES") # rubocop:disable Rails/SkipsModelValidations
      holder = hold(pt, 1)
      holder.player.user.update!(country: "FR")

      board = Board.new(country: "pt")
      assert_equal [pt.id], board.played.map(&:id)
      assert_equal [0, 1, 1], [board.upcoming_count, board.played_count, board.events_count]
      assert_equal 0, board.qualified(page: 1)[:total]
      assert_equal 2, board.figures[:events]
      assert_equal 1, Board.new(country: "FR").qualified(page: 1)[:total]
    end

    test "champions merge partners in either order, skip winners without a commander, most wins first" do
      winners = [["Tymna the Weaver / Kraum, Ludevic's Opus"], ["Kraum, Ludevic's Opus / Tymna the Weaver"],
                 ["Kinnan, Bonder Prodigy"], [""]]
      winners.each_with_index do |(commander), i|
        event = qualifier(:finished, days: -(i + 1))
        event.event_participants.find_by(final_position: 1).update_columns(commander: commander) # rubocop:disable Rails/SkipsModelValidations
      end

      champions = Board.new.champions
      assert_equal([["Kraum, Ludevic's Opus", "Tymna the Weaver"], ["Kinnan, Bonder Prodigy"]],
                   champions.pluck(:names))
      assert_equal [2, 1], champions.pluck(:wins)
      assert_in_delta 2 / 3.0, champions.first[:share]
    end

    test "the latest holders, newest first, five at most" do
      event = qualifier(:finished, days: -1, players: 6, tickets: 6)
      tickets =
        (1..6).map do |number|
          travel 1.minute
          hold(event, number)
          event.road_tickets.find_by!(number: number)
        end

      assert_equal tickets.last(5).reverse.map(&:id), Board.new.latest(5).map(&:id)
    end

    test "a guest holder is listed by name, without an account" do
      event = qualifier(:finished, days: -1)
      guest = event.event_participants.create!(player_name: "Convidado Road", accepted_terms: true)
      event.road_tickets.create!(event_participant: guest, number: 1)

      rows = Board.new.qualified(page: 1)
      assert_equal 1, rows[:total]
      assert_nil rows[:rows].first.event_participant.player.user
      assert_equal "Convidado Road", rows[:rows].first.event_participant.player.name
      assert_equal 1, Board.new.figures[:qualified]
    end

    test "qualified players: newest event first, then by ticket, fifty a page; taken-off events leave" do
      older = qualifier(:finished, days: -4, tickets: 2)
      newer = qualifier(:finished, days: -1, tickets: 2)
      off = qualifier(:finished, days: -1)
      hold(older, 1)
      hold(newer, 2)
      hold(newer, 1)
      hold(off, 1)
      off.update_columns(road_excluded: true) # rubocop:disable Rails/SkipsModelValidations

      rows = Board.new.qualified(page: 1)
      assert_equal([[newer.id, 1], [newer.id, 2], [older.id, 1]], rows[:rows].map do |ticket|
        [ticket.event_id, ticket.number]
      end)
      assert_equal 3, rows[:total]
      assert_equal 50, rows[:rows].limit_value
      assert_equal [off.id], Board.new.excluded.map(&:id)
    end

    private

    def qualifier(state, days:, tickets: 1, players: 4)
      event = TournamentBuilder.build(players: players, organizer: event_organizers(:standard_organizer), state: state)
      start = days.days.from_now
      event.update_columns(road_ticket_count: tickets, start_time: start, end_time: start + 8.hours, country: "PT") # rubocop:disable Rails/SkipsModelValidations
      if state == :finished
        event.event_participants.order(:id).each_with_index do |entry, i|
          entry.update_column(:final_position, i + 1) # rubocop:disable Rails/SkipsModelValidations
        end
      end
      event.reload
    end

    # Gives ticket `number` to the player in that final place (or the number-th player), returning the holder.
    def hold(event, number)
      entry = event.event_participants.find_by(final_position: number) ||
              event.event_participants.order(:id).offset(number - 1).first
      event.road_tickets.create!(event_participant: entry, number: number)
      entry
    end
  end
end
