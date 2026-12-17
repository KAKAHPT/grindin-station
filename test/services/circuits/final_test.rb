# frozen_string_literal: true

require "test_helper"

# What the organizer does with a circuit's final (owner, 2026-12-17): invite the seats, take a player out, put them
# back. Everything sent is an ordinary invitation of the final tournament.
module Circuits
  class FinalTest < ActiveSupport::TestCase
    include ActionMailer::TestHelper

    setup do
      @organizer = event_organizers(:standard_organizer)
      @by = users(:organizer_user)
      @circuit = circuits(:standard_circuit)
      @final = tournament("Final", :registration_open)
      @circuit.update!(ending: "final", final_event: @final, final_spots: 3)
      @played = tournament("Played", :finished, circuit: @circuit)
      @players = %i[player_one player_two player_three player_four].map { |key| players(key) }
      @players.each_with_index do |player, index|
        CircuitStanding.create!(circuit: @circuit, player: player, points: 400 - (index * 100))
      end
    end

    def tournament(name, state, circuit: nil)
      event = Tournament.create!(name: name, event_organizer: @organizer, circuit: circuit, state: :registration_open,
                                 start_time: 30.days.from_now, end_time: 30.days.from_now + 8.hours)
      event.update_columns(state: Tournament.states.fetch(state.to_s)) # rubocop:disable Rails/SkipsModelValidations
      event
    end

    def invite = Final::Invite.call(@circuit.reload, by: @by)
    def invited_users = @final.event_invitations.pluck(:user_id).sort

    def refusal
      yield
      flunk "not refused"
    rescue Final::Refused => e
      e.reason
    end

    test "Invite sends one invitation and one e-mail to each seat, once" do
      assert_enqueued_emails 3 do
        assert_equal 3, invite
      end
      assert_equal @players.first(3).map(&:user_id).sort, invited_users
      assert_equal [@by.id], @final.event_invitations.distinct.pluck(:invited_by_id)

      assert_no_enqueued_emails do
        assert_equal 0, invite
      end
      assert_equal 3, @final.event_invitations.count
    end

    test "Invite is audited with its count" do
      invite

      audit = AuditEvent.where(action: "circuit_final_invited").last
      assert_equal @circuit, audit.subject
      assert_equal 3, audit.data["count"]
    end

    test "Invite waits for every circuit event and for the final's registration" do
      coming = tournament("Coming", :registration_open, circuit: @circuit)
      assert_equal(:not_ready, refusal { invite })

      coming.update_columns(state: Tournament.states.fetch("finished")) # rubocop:disable Rails/SkipsModelValidations
      @final.update_columns(state: Tournament.states.fetch("draft")) # rubocop:disable Rails/SkipsModelValidations
      assert_equal(:final_not_open, refusal { invite })
      assert_empty @final.event_invitations
    end

    test "Invite is refused without a final" do
      @circuit.update!(ending: "standings", final_event: nil, final_spots: nil)

      assert_equal(:no_final, refusal { invite })
    end

    test "Take out passes the seat on and takes back a standing invitation, once" do
      invite

      assert_difference -> { AuditEvent.where(action: "circuit_final_removed").count }, 1 do
        2.times { Final::Remove.call(@circuit, @players[1], by: @by) }
      end
      assert_equal 1, @circuit.final_removals.count
      assert_equal @by, @circuit.final_removals.first.removed_by
      assert_not_includes invited_users, @players[1].user_id
      assert_equal 1, invite
      assert_includes invited_users, @players[3].user_id
    end

    test "a player already in the final cannot be taken out" do
      EventParticipant.create!(event: @final, player: @players[0], accepted_terms: true)

      assert_equal(:registered, refusal { Final::Remove.call(@circuit, @players[0], by: @by) })
      assert_empty @circuit.final_removals
    end

    test "Put back gives the player their place in the list again" do
      Final::Remove.call(@circuit, @players[1], by: @by)

      assert_difference -> { AuditEvent.where(action: "circuit_final_put_back").count }, 1 do
        2.times { Final::PutBack.call(@circuit, @players[1], by: @by) }
      end
      assert_empty @circuit.final_removals
      assert_equal [1, 2, 3], FinalList.new(@circuit.reload).seats.map(&:place)
    end
  end
end
