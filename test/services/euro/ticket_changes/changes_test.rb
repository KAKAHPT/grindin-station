# frozen_string_literal: true

require "test_helper"

module Euro
  module TicketChanges
    class ChangesTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
      include EuroTickets

      REASON = "The player wrote to say they cannot travel in June."

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        euro_seats(100)
        euro_pool("ES", 30)
        @catalunya.update!(tickets: 10)
        @entry = euro_finished(@catalunya, tickets: 2)
        @placed = euro_placed(@entry)
        @ticket = euro_qualified(@entry, :player_three, place: 1)
      end

      def refused(reason, number = nil, &block)
        error = assert_raises(Refused, &block)
        assert_equal [reason, number].compact, [error.reason, error.number].compact
      end

      def as(user) = euro_access(users(user))

      def ask(kind: "replace", to: @placed[2], user: :player_three, note: REASON, ticket: @ticket)
        Ask.call(by: as(user), ticket: ticket, kind: kind, participant_id: to&.id, note: note)
      end

      test "a replacement climbs the chain; accepted, the new player holds an approved, unpaid ticket" do
        Tickets::MarkPaid.call(by: as(:player_one), ticket: @ticket)
        change = ask
        assert_equal "with_country", change.state
        SendOn.call(by: as(:player_two), request: change)
        assert_equal "with_final", change.reload.state

        Accept.call(by: as(:player_one), request: change)

        assert_equal "accepted", change.reload.state
        assert_equal "replaced", @ticket.reload.state
        fresh = change.new_ticket
        assert_equal ["approved", @placed[2].player_id, @entry.id], [fresh.state, fresh.player_id, fresh.euro_event_id]
        assert_not_predicate fresh, :paid?
        assert_equal 1, @entry.reload.tickets_given
        assert_equal [2, 10, 30], [@entry.tickets, @catalunya.reload.tickets, Ledger.new.pool("ES")]
        assert_includes users(:player_three).notifications.pluck(:kind), "euro_change_accepted"
      end

      test "a release returns one seat to the free seats" do
        change = ask(kind: "release", to: nil)
        SendOn.call(by: as(:player_two), request: change)
        Accept.call(by: as(:player_one), request: change)

        assert_equal "released", @ticket.reload.state
        assert_nil change.reload.new_ticket
        assert_equal [1, 9, 29], [@entry.reload.tickets, @catalunya.reload.tickets, Ledger.new.pool("ES")]
        assert_equal 71, Ledger.new.free
        assert_equal 0, Figures.new(Championship.current).qualified
      end

      test "a country TO's own event goes straight to the Final TO" do
        entry = euro_finished(@spain, tickets: 1)
        ticket = euro_qualified(entry, :player_two)

        change = Ask.call(by: as(:player_two), ticket: ticket, kind: "release", participant_id: nil, note: REASON)
        assert_equal "with_final", change.state
        Accept.call(by: as(:player_one), request: change)
        assert_equal [0, 29], [entry.reload.tickets, Ledger.new.pool("ES")]
      end

      test "only the event's own TO asks, with a reason, for an approved ticket, one request at a time" do
        refused(:not_allowed) { ask(user: :player_two) }
        refused(:not_allowed) { ask(user: :player_one) }
        refused(:reason_required) { ask(note: "can't") }
        refused(:bad_kind) { ask(kind: "swap") }
        given = euro_give(@entry, :player_three, @placed[1]).first
        refused(:not_allowed) { ask(ticket: given) }

        ask
        refused(:already_asked) { ask(kind: "release", to: nil) }
      end

      test "a replacement comes from that tournament's standings and holds no ticket" do
        other = euro_finished(@spain, tickets: 2)
        refused(:not_a_player) { ask(to: euro_placed(other).first) }
        refused(:not_a_player) { ask(to: nil) }
        refused(:not_a_player) { ask(to: @placed[0]) }
        euro_give(@entry, :player_three, @placed[1])
        refused(:already_qualified) { ask(to: @placed[1]) }
      end

      test "the replacement lost their free place meanwhile: accepting is refused and nothing changes" do
        change = ask
        SendOn.call(by: as(:player_two), request: change)
        other = euro_finished(@spain, tickets: 1)
        same = euro_placed(other).first
        same.update_columns(player_id: @placed[2].player_id) # rubocop:disable Rails/SkipsModelValidations
        euro_give(other, :player_two, same)

        refused(:already_qualified) { Accept.call(by: as(:player_one), request: change) }
        assert_equal ["with_final", "approved"], [change.reload.state, @ticket.reload.state]
      end

      test "while a request is open the ticket is frozen for paid and unpaid" do
        change = ask
        refused(:change_open) { Tickets::MarkPaid.call(by: as(:player_one), ticket: @ticket) }

        Withdraw.call(by: as(:player_three), request: change)
        Tickets::MarkPaid.call(by: as(:player_one), ticket: @ticket)
        ask
        refused(:change_open) { Tickets::UndoPaid.call(by: as(:player_one), ticket: @ticket) }
      end

      test "the country TO sends back with a reason; the Final TO declines with a reason" do
        change = ask
        refused(:reason_required) { SendBack.call(by: as(:player_two), request: change, note: "") }
        refused(:not_allowed) { Accept.call(by: as(:player_two), request: change) }
        refused(:not_allowed) { Accept.call(by: as(:player_one), request: change) }
        SendBack.call(by: as(:player_two), request: change, note: "Ask them once more, please.")
        assert_equal "sent_back", change.reload.state
        assert_includes users(:player_three).notifications.pluck(:kind), "euro_change_sent_back"

        again = ask
        SendOn.call(by: as(:player_two), request: again)
        refused(:reason_required) { Decline.call(by: as(:player_one), request: again, note: nil) }
        refused(:not_allowed) { Decline.call(by: as(:player_two), request: again, note: REASON) }
        Decline.call(by: as(:player_one), request: again, note: "They confirmed to me they are coming.")
        assert_equal ["declined", "approved"], [again.reload.state, @ticket.reload.state]
        Tickets::MarkPaid.call(by: as(:player_one), ticket: @ticket)
      end

      test "each step is audited and told to the next person" do
        change = ask
        assert_includes users(:player_two).notifications.pluck(:kind), "euro_change_waiting"
        SendOn.call(by: as(:player_two), request: change)
        assert_includes users(:player_one).notifications.pluck(:kind), "euro_change_waiting"
        Accept.call(by: as(:player_one), request: change)

        assert_equal %w[euro_change_asked euro_change_sent_on euro_change_accepted],
                     AuditEvent.where("action LIKE 'euro_change_%'").order(:created_at).pluck(:action)
      end

      test "removing the TO withdraws their open requests about players and for more tickets" do
        ticket = @ticket
        Tickets::Approve.call(by: as(:player_one), ticket: euro_give(@entry, :player_three, @placed[1]).first)
        change = Ask.call(by: euro_access(users(:player_three)), ticket: ticket, kind: "release",
                          note: "Cannot travel that weekend")
        more = TicketRequests::Ask.call(by: euro_access(users(:player_three)), euro_event: @entry, amount: 1,
                                        note: "One more player deserves it")

        assert_equal true, Roles::Remove.call(by: users(:admin_user), role: @catalunya)
        assert_equal %w[withdrawn withdrawn], [change.reload.state, more.reload.state]
        assert_not ticket.reload.frozen_by_change?
      end
    end
  end
end
