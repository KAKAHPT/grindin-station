# frozen_string_literal: true

require "test_helper"

module Euro
  module TicketRequests
    class MoreTicketsTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
      include EuroTickets

      REASON = "Sixty players signed up, more than we planned for."

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        @portugal = euro_country_to(users(:player_four), country: "PT")
        euro_seats(100)
        euro_pool("ES", 30)
        euro_pool("PT", 60)
        @catalunya.update!(tickets: 10)
        @regional = euro_accepted(@catalunya, tickets: 10)
        @national = euro_accepted(@spain, tickets: 8)
      end

      def ask(entry, user, amount: 4, note: REASON)
        Ask.call(by: euro_access(users(user)), euro_event: entry, amount: amount, note: note)
      end

      def refused(reason, number = nil, &block)
        error = assert_raises(Refused, &block)
        assert_equal [reason, number].compact, [error.reason, error.number].compact
      end

      test "a regional TO asks their country TO, who gives from the country's free tickets" do
        request = ask(@regional, :player_three)
        assert_equal ["with_country", 4], [request.state, request.amount]
        assert_equal ["euro_tickets_asked"], users(:player_two).notifications.pluck(:kind)

        Grant.call(by: euro_access(users(:player_two)), request: request)

        assert_equal "granted", request.reload.state
        assert_equal [14, 14, 30], [@catalunya.reload.tickets, @regional.reload.tickets, Ledger.new.pool("ES")]
        assert_equal 8, Ledger.new.pool_free("ES")
        assert_equal ["euro_tickets_granted"], users(:player_three).notifications.pluck(:kind)
        assert_equal %w[asked granted], request.messages.order(:created_at).pluck(:kind)
      end

      test "the country TO gives fewer than asked, never more" do
        request = ask(@regional, :player_three, amount: 6)
        refused(:over_asked, 6) { Grant.call(by: euro_access(users(:player_two)), request: request, amount: 7) }

        Grant.call(by: euro_access(users(:player_two)), request: request, amount: 2, note: "Two is what we have.")
        assert_equal [2, 6], [request.reload.amount, request.amount_asked]
        assert_equal [12, 12], [@catalunya.reload.tickets, @regional.reload.tickets]
      end

      test "the country TO cannot give what the country does not have, and forwards to the Final TO" do
        request = ask(@regional, :player_three, amount: 15)
        refused(:no_room, 3) { Grant.call(by: euro_access(users(:player_two)), request: request) }
        assert_equal "with_country", request.reload.state

        Forward.call(by: euro_access(users(:player_two)), request: request)
        assert_equal "with_final", request.reload.state
        assert_equal ["euro_tickets_asked"], users(:player_one).notifications.pluck(:kind)
      end

      test "the Final TO's grant raises the pool, the share and the event together, inside the seats" do
        request = ask(@regional, :player_three, amount: 10)
        Forward.call(by: euro_access(users(:player_two)), request: request)

        Grant.call(by: euro_access(users(:player_one)), request: request)

        assert_equal [40, 20, 20], [Ledger.new.pool("ES"), @catalunya.reload.tickets, @regional.reload.tickets]
        assert_equal 0, Ledger.new.free
        assert_equal 12, Ledger.new.pool_free("ES")
      end

      test "a country TO's own event asks the Final TO directly; the grant never passes the seats" do
        request = ask(@national, :player_two, amount: 11)
        assert_equal "with_final", request.state
        refused(:no_seats, 10) { Grant.call(by: euro_access(users(:player_one)), request: request) }
        assert_equal [30, 8], [Ledger.new.pool("ES"), @national.reload.tickets]

        Grant.call(by: euro_access(users(:player_one)), request: request, amount: 10)
        assert_equal [40, 18], [Ledger.new.pool("ES"), @national.reload.tickets]
      end

      test "a reason is required to ask and to decline" do
        refused(:reason_required) { ask(@regional, :player_three, note: "more") }
        refused(:reason_required) { ask(@regional, :player_three, note: nil) }
        assert_equal 0, TicketRequest.count

        request = ask(@regional, :player_three)
        refused(:reason_required) { Decline.call(by: euro_access(users(:player_two)), request: request, note: " ") }
        Decline.call(by: euro_access(users(:player_two)), request: request, note: "The pool is spoken for.")
        assert_equal "declined", request.reload.state
        assert_equal ["euro_tickets_declined"], users(:player_three).notifications.pluck(:kind)
        assert_equal [10, 10], [@catalunya.reload.tickets, @regional.reload.tickets]
      end

      test "only the event's own TO asks, for an accepted event, one request at a time" do
        refused(:not_allowed) { ask(@regional, :player_two) }
        refused(:not_allowed) { ask(@regional, :player_one) }
        refused(:not_allowed) { ask(@national, :player_four) }
        @national.update!(state: "with_final")
        refused(:not_allowed) { ask(@national, :player_two) }

        ask(@regional, :player_three)
        refused(:already_asked) { ask(@regional, :player_three) }
      end

      test "wrong numbers are refused" do
        ["0", "-1", "abc", "", nil, "10000"].each do |wrong|
          refused(:bad_number) { ask(@regional, :player_three, amount: wrong) }
        end
      end

      test "nobody outside the chain answers, and nothing is answered twice" do
        request = ask(@regional, :player_three)
        refused(:not_allowed) { Grant.call(by: euro_access(users(:player_four)), request: request) }
        refused(:not_allowed) { Grant.call(by: euro_access(users(:player_three)), request: request) }
        refused(:not_allowed) { Grant.call(by: euro_access(users(:player_one)), request: request) }
        refused(:not_allowed) { Forward.call(by: euro_access(users(:player_one)), request: request) }

        Grant.call(by: euro_access(users(:player_two)), request: request)
        refused(:not_allowed) { Grant.call(by: euro_access(users(:player_two)), request: request) }
        refused(:not_allowed) { Withdraw.call(by: euro_access(users(:player_three)), request: request) }
        assert_equal 14, @regional.reload.tickets
      end

      test "the asker withdraws while it waits" do
        request = ask(@regional, :player_three)
        refused(:not_allowed) { Withdraw.call(by: euro_access(users(:player_two)), request: request) }
        Withdraw.call(by: euro_access(users(:player_three)), request: request)

        assert_equal "withdrawn", request.reload.state
        assert_equal "with_country", ask(@regional, :player_three).state
      end

      test "with the switch off nobody asks; a request on its way is still answered" do
        request = ask(@regional, :player_three)
        Permissions.set!(:tos_ask_tickets, false)

        refused(:asking_off) { ask(@national, :player_two) }
        Grant.call(by: euro_access(users(:player_two)), request: request)
        assert_equal "granted", request.reload.state
      end

      test "a canceled tournament's request cannot be granted" do
        request = ask(@regional, :player_three)
        @regional.event.update_column(:state, ::Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

        refused(:tournament_gone) { Grant.call(by: euro_access(users(:player_two)), request: request) }
        refused(:tournament_gone) { ask(@regional, :player_three) }
      end

      test "each step is audited with the numbers" do
        request = ask(@regional, :player_three)
        Grant.call(by: euro_access(users(:player_two)), request: request, amount: 3)

        rows = AuditEvent.where(action: %w[euro_tickets_asked euro_tickets_granted]).order(:created_at)
        assert_equal %w[euro_tickets_asked euro_tickets_granted], rows.map(&:action)
        assert_equal 3, rows.last.data["amount"]
      end
    end
  end
end
