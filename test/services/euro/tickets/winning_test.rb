# frozen_string_literal: true

require "test_helper"

module Euro
  module Tickets
    class WinningTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
      include EuroTickets

      REASON = "This player already told us they cannot travel."

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        @portugal = euro_country_to(users(:player_four), country: "PT")
        euro_seats(100)
        euro_pool("ES", 30)
        @catalunya.update!(tickets: 10)
        @entry = euro_finished(@catalunya, tickets: 3)
        @placed = euro_placed(@entry)
      end

      def refused(reason, number = nil, &block)
        error = assert_raises(Refused, &block)
        assert_equal [reason, number].compact, [error.reason, error.number].compact
      end

      def final = euro_access(users(:player_one))

      test "the event's own TO gives tickets to players of its final standings" do
        tickets = euro_give(@entry, :player_three, @placed[0], @placed[1])

        assert_equal %w[given given], tickets.map(&:state)
        assert_equal @placed.first(2).map(&:player_id), tickets.map(&:player_id)
        assert_equal 2, @entry.reload.tickets_given
        assert_equal ["euro_ticket_to_approve"], users(:player_one).notifications.pluck(:kind)
        assert_equal 2, AuditEvent.where(action: "euro_ticket_given").count
      end

      test "never more tickets than the event has, counting the ones already given" do
        refused(:too_many, 1) { euro_give(@entry, :player_three, *@placed.first(4)) }
        assert_equal 0, Ticket.count

        euro_give(@entry, :player_three, @placed[0], @placed[1])
        refused(:too_many, 1) { euro_give(@entry, :player_three, @placed[2], @placed[3]) }
        euro_give(@entry, :player_three, @placed[2])
        assert_equal 3, @entry.reload.tickets_given
      end

      test "only the event's own TO gives: not the country TO, not the Final TO, not a site admin" do
        %i[player_two player_one admin_user player_four].each do |user|
          refused(:not_allowed) { euro_give(@entry, user, @placed[0]) }
        end
      end

      test "tickets are given only after the tournament finished, to its own players, and something must be ticked" do
        running = euro_accepted(@catalunya, tickets: 2)
        refused(:not_finished) { euro_give(running, :player_three, running.event.event_participants.first) }
        refused(:not_a_player) { euro_give(@entry, :player_three, running.event.event_participants.first) }
        refused(:nobody_picked) { euro_give(@entry, :player_three) }

        dropped = @placed[4]
        dropped.update_columns(final_position: nil, waitlisted: true) # rubocop:disable Rails/SkipsModelValidations
        refused(:not_a_player) { euro_give(@entry, :player_three, dropped) }
      end

      test "a player holds one ticket in the whole championship" do
        other = euro_finished(@spain, tickets: 2)
        same = other.event.event_participants.order(:final_position).first
        same.update_columns(player_id: @placed[0].player_id) # rubocop:disable Rails/SkipsModelValidations
        euro_give(@entry, :player_three, @placed[0])

        refused(:already_qualified) { euro_give(other, :player_two, same) }
        refused(:already_qualified) { euro_give(@entry, :player_three, @placed[0]) }
        assert_equal 1, Ticket.count
        assert_raises(ActiveRecord::RecordNotUnique) do
          Ticket.create!(euro_event: other, player_id: same.player_id, event_participant: same, state: "approved")
        end
      end

      test "the Final TO approves; the player is told and counts as qualified" do
        ticket = euro_give(@entry, :player_three, @placed[0]).first
        refused(:not_allowed) { Approve.call(by: euro_access(users(:player_two)), ticket: ticket) }
        refused(:not_allowed) { Approve.call(by: euro_access(users(:player_three)), ticket: ticket) }

        Approve.call(by: final, ticket: ticket)

        assert_equal ["approved", users(:player_one)], [ticket.reload.state, ticket.approved_by]
        assert_not_nil ticket.approved_at
        assert_equal 1, Figures.new(Championship.current).qualified
        assert_equal 99, Figures.new(Championship.current).to_win
        refused(:not_allowed) { Approve.call(by: final, ticket: ticket) }
      end

      test "a ticket sent back, with a reason, frees the place and the player" do
        ticket = euro_give(@entry, :player_three, *@placed.first(3)).first
        refused(:reason_required) { SendBack.call(by: final, ticket: ticket, note: "no") }
        refused(:not_allowed) { SendBack.call(by: euro_access(users(:player_two)), ticket: ticket, note: REASON) }

        SendBack.call(by: final, ticket: ticket, note: REASON)

        assert_equal "sent_back", ticket.reload.state
        assert_equal [REASON], ticket.messages.pluck(:body)
        assert_equal ["euro_ticket_sent_back"], users(:player_three).notifications.pluck(:kind)
        assert_equal 2, @entry.reload.tickets_given
        euro_give(@entry, :player_three, @placed[3])
        other = euro_finished(@spain, tickets: 1)
        same = other.event.event_participants.order(:final_position).first
        same.update_columns(player_id: ticket.player_id) # rubocop:disable Rails/SkipsModelValidations
        assert_equal "given", euro_give(other, :player_two, same).first.state
        refused(:not_allowed) { SendBack.call(by: final, ticket: ticket.reload, note: REASON) }
      end

      test "an approved ticket is paid by the Final TO, which tells the organizing TO and the country TO" do
        ticket = euro_qualified(@entry, :player_three)
        refused(:not_allowed) { MarkPaid.call(by: euro_access(users(:player_three)), ticket: ticket) }
        refused(:not_allowed) { MarkPaid.call(by: euro_access(users(:player_two)), ticket: ticket) }

        MarkPaid.call(by: final, ticket: ticket)

        assert_equal users(:player_one), ticket.reload.paid_by
        assert_predicate ticket, :paid?
        assert_equal ["euro_ticket_paid"],
                     users(:player_three).notifications.where(kind: "euro_ticket_paid").pluck(:kind)
        assert_equal 1, users(:player_two).notifications.where(kind: "euro_ticket_paid").count
        refused(:not_allowed) { MarkPaid.call(by: final, ticket: ticket) }

        UndoPaid.call(by: final, ticket: ticket)
        assert_not_predicate ticket.reload, :paid?
        assert_nil ticket.paid_by
        refused(:not_allowed) { UndoPaid.call(by: final, ticket: ticket) }
      end

      test "a ticket not yet approved is never paid" do
        ticket = euro_give(@entry, :player_three, @placed[0]).first

        refused(:not_allowed) { MarkPaid.call(by: final, ticket: ticket) }
      end

      test "closing the tickets returns the rest to the share" do
        euro_give(@entry, :player_three, @placed[0])
        assert_equal 7, Ledger.new.room(@catalunya)
        refused(:not_allowed) { Close.call(by: euro_access(users(:player_two)), euro_event: @entry) }

        Close.call(by: euro_access(users(:player_three)), euro_event: @entry)

        assert_equal 1, @entry.reload.tickets
        assert_equal 9, Ledger.new.room(@catalunya)
        refused(:too_many, 1) { euro_give(@entry, :player_three, @placed[1]) }
        refused(:nothing_to_close) { Close.call(by: euro_access(users(:player_three)), euro_event: @entry) }
      end

      test "the Final TO lowers an accepted event's tickets, never below the ones given, and never raises them" do
        euro_give(@entry, :player_three, @placed[0], @placed[1])
        refused(:below_given, 2) { Lower.call(by: final, euro_event: @entry, tickets: 1) }
        refused(:only_lower) { Lower.call(by: final, euro_event: @entry, tickets: 4) }
        refused(:not_allowed) { Lower.call(by: euro_access(users(:player_two)), euro_event: @entry, tickets: 2) }

        Lower.call(by: final, euro_event: @entry, tickets: 2)
        assert_equal 2, @entry.reload.tickets
        assert_equal 8, Ledger.new.room(@catalunya)
      end

      test "a canceled tournament keeps only the tickets already given" do
        euro_give(@entry, :player_three, @placed[0])
        @entry.event.update_column(:state, ::Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

        assert_equal 9, Ledger.new.room(@catalunya)
        assert_equal 21, Ledger.new.committed("ES") + 11
      end

      test "a guest can hold a ticket" do
        guest = @entry.event.event_participants.create!(player_name: "Guest Winner", accepted_terms: true)
        guest.update_columns(final_position: 7) # rubocop:disable Rails/SkipsModelValidations
        ticket = euro_give(@entry, :player_three, guest).first
        Approve.call(by: final, ticket: ticket)

        assert_equal "Guest Winner", ticket.reload.name
        assert_nil ticket.player.user
      end

      test "a TO with tickets still to give or to approve is not removed" do
        assert_equal :has_tickets_to_give, Roles::Remove.call(by: users(:admin_user), role: @catalunya)

        given = euro_give(@entry, :player_three, @placed[0]).first
        Close.call(by: euro_access(users(:player_three)), euro_event: @entry)
        assert_equal :has_tickets_to_approve, Roles::Remove.call(by: users(:admin_user), role: @catalunya)

        Approve.call(by: final, ticket: given)
        assert_equal true, Roles::Remove.call(by: users(:admin_user), role: @catalunya)
      end
    end
  end
end
