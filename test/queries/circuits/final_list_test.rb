# frozen_string_literal: true

require "test_helper"

# The seats of a circuit's final (owner, 2026-12-17): the first final_spots players of the standings who are not out
# (taken out, said they cannot go, or no account to invite), and what each seat's invitation is.
module Circuits
  class FinalListTest < ActiveSupport::TestCase
    setup do
      @organizer = event_organizers(:standard_organizer)
      @circuit = circuits(:standard_circuit)
      @final = event("Final", state: :registration_open)
      @circuit.update!(ending: "final", final_event: @final, final_spots: 3)
      @players = %i[player_one player_two player_three player_four player_five player_six].map { |key| players(key) }
      @players.each_with_index do |player, index|
        CircuitStanding.create!(circuit: @circuit, player: player, points: 600 - (index * 100))
      end
    end

    def event(name, state:, circuit: nil)
      tournament = Tournament.create!(name: name, event_organizer: @organizer, circuit: circuit,
                                      state: :registration_open, start_time: 30.days.from_now,
                                      end_time: 30.days.from_now + 8.hours)
      tournament.update_columns(state: Tournament.states.fetch(state.to_s)) # rubocop:disable Rails/SkipsModelValidations
      tournament
    end

    def list = FinalList.new(@circuit.reload)
    def places(rows) = rows.map(&:place)
    def marks(rows) = rows.map { |row| [row.place, row.state] }
    def invite(player) = @final.event_invitations.create!(user: player.user)

    test "the first players of the standings take the seats, all still to invite" do
      seats = list.seats

      assert_equal [1, 2, 3], places(seats)
      assert_equal %w[to_invite] * 3, seats.map(&:state)
      assert_equal @players.first(3), seats.map(&:player)
      assert_equal seats, list.to_invite
      assert_empty list.out
    end

    test "a player taken out passes the seat to the next one and is listed as out" do
      @circuit.final_removals.create!(player: @players[1])

      assert_equal [1, 3, 4], places(list.seats)
      assert_equal [[2, "removed"]], marks(list.out)
    end

    test "a player who said they cannot go passes the seat on too" do
      @circuit.final_removals.create!(player: @players[1])
      invite(@players[2]).update!(declined_at: Time.current)

      assert_equal [1, 4, 5], places(list.seats)
      assert_equal [[2, "removed"], [3, "declined"]], marks(list.out)
    end

    test "a guest or a removed account is never a seat" do
      @players[0].update!(user: nil, guest_name: "Walk-in")
      @players[1].user.update_columns(anonymized_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

      assert_equal [3, 4, 5], places(list.seats)
      assert_equal %w[no_account no_account], list.out.map(&:state)
    end

    test "a seat already in the final is registered, an invited one invited" do
      EventParticipant.create!(event: @final, player: @players[0], accepted_terms: true)
      invite(@players[1])

      assert_equal %w[registered invited to_invite], list.seats.map(&:state)
      assert_equal [3], places(list.to_invite)
    end

    test "an invited player the standings moved below the seats is still listed as also invited" do
      invite(@players[2])
      @circuit.circuit_standings.find_by!(player: @players[2]).update!(points: 1)

      assert_equal [1, 2, 3], places(list.seats)
      assert_equal [[6, "invited"]], marks(list.also_invited)
    end

    test "a taken-out player stays listed to be put back even when the seats end above them" do
      @circuit.final_removals.create!(player: @players[5])

      assert_equal [[6, "removed"]], marks(list.out)
    end

    test "ready once every circuit event is over, canceled ones left out" do
      assert_not list.ready?, "no events"

      played = event("Played", state: :finished, circuit: @circuit)
      event("Called off", state: :canceled, circuit: @circuit)
      coming = event("Coming", state: :registration_open, circuit: @circuit)

      assert_not list.ready?
      assert_equal 1, list.events_left

      coming.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
      assert list.ready?
      assert_equal 0, list.events_left
      assert played
    end

    test "never ready without a final" do
      event("Played", state: :finished, circuit: @circuit)
      @circuit.update!(ending: "standings", final_event: nil, final_spots: nil)

      assert_not list.ready?
      assert_empty list.seats
    end

    test "the final's player limit under the places is told" do
      assert_nil list.room

      @final.update!(maximum_participants: 2)
      assert_equal 2, list.room
    end
  end
end
