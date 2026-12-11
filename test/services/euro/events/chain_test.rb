# frozen_string_literal: true

require "test_helper"

module Euro
  module Events
    class ChainTestCase < ActiveSupport::TestCase
      include EuroCircuit

      REASON = "The date clashes with another event."

      setup do
        @final = euro_final_to(users(:player_one))
        @spain = euro_country_to(users(:player_two), country: "ES")
        @catalunya = euro_regional_to(users(:player_three), parent: @spain)
        @portugal = euro_country_to(users(:player_four), country: "PT")
        euro_seats(100)
        euro_pool("ES", 30)
        euro_pool("PT", 20)
        @catalunya.update!(tickets: 10)
      end

      def by(name) = euro_access(users(name))

      def submit(role, user, tickets: 4, note: nil, tournament: nil)
        Submit.call(by: by(user), event: tournament || euro_tournament(role), tickets: tickets, note: note)
      end

      def refused(reason, number = nil, &block)
        error = assert_raises(Refused, &block)
        assert_equal reason, error.reason
        assert_equal number, error.number if number
      end

      def notices(kind, user) = Notification.where(kind: kind, user: users(user)).count
    end

    class ChainTest < ChainTestCase
      test "a regional TO's event goes to the country TO, then the Final TO, then is accepted" do
        entry = submit(@catalunya, :player_three, note: "Our yearly open.")

        assert_equal "with_country", entry.state
        assert_equal @spain, entry.holder
        assert_equal 1, notices("euro_event_waiting", :player_two)
        assert_equal 0, notices("euro_event_waiting", :player_one)

        SendOn.call(by: by(:player_two), euro_event: entry, tickets: 3)
        assert_equal ["with_final", 3, 4], [entry.reload.state, entry.tickets, entry.tickets_asked]
        assert_equal :final, entry.holder
        assert_equal 1, notices("euro_event_waiting", :player_one)

        Accept.call(by: by(:player_one), euro_event: entry)
        assert_equal "accepted", entry.reload.state
        assert_equal users(:player_one), entry.decided_by
        assert_equal 1, notices("euro_event_accepted", :player_three)
        assert_equal 3, Ledger.new.used(@catalunya)
        assert_equal %w[submitted sent_on accepted], entry.messages.order(:created_at).pluck(:kind)
        assert_equal "Our yearly open.", entry.messages.order(:created_at).first.body
      end

      test "a country TO's event goes straight to the Final TO" do
        entry = submit(@spain, :player_two)

        assert_equal "with_final", entry.state
        assert_equal 1, notices("euro_event_waiting", :player_one)
      end

      test "each step is audited" do
        entry = submit(@spain, :player_two)
        Accept.call(by: by(:player_one), euro_event: entry, tickets: 2, note: "Two for now.")

        assert_equal %w[euro_event_submitted euro_event_accepted],
                     AuditEvent.where(action: %w[euro_event_submitted
                                                 euro_event_accepted]).order(:created_at).pluck(:action)
        assert_equal 2, entry.reload.tickets
      end

      test "accepting spends tickets and is refused, with the missing number, when the share has no room" do
        entry = submit(@catalunya, :player_three, tickets: 12)
        SendOn.call(by: by(:player_two), euro_event: entry)

        refused(:no_room, 2) { Accept.call(by: by(:player_one), euro_event: entry) }
        assert_equal "with_final", entry.reload.state
        Accept.call(by: by(:player_one), euro_event: entry, tickets: 10)
        assert_equal 0, Ledger.new.room(@catalunya)
      end

      test "a pending submission reserves nothing" do
        submit(@spain, :player_two, tickets: 20)
        second = submit(@spain, :player_two, tickets: 20)

        Accept.call(by: by(:player_one), euro_event: second)
        assert_equal 0, Ledger.new.pool_free("ES")
      end

      test "sent back with a reason, the submitter answers and it walks the chain again" do
        entry = submit(@catalunya, :player_three)
        SendOn.call(by: by(:player_two), euro_event: entry)
        SendBack.call(by: by(:player_one), euro_event: entry, note: REASON)

        assert_equal "sent_back", entry.reload.state
        assert_equal @catalunya, entry.holder
        assert_equal 1, notices("euro_event_sent_back", :player_three)

        Resubmit.call(by: by(:player_three), euro_event: entry, tickets: 2, note: "Moved to the 14th.")
        assert_equal ["with_country", 2], [entry.reload.state, entry.tickets]
        assert_equal 2, notices("euro_event_waiting", :player_two)
      end

      test "the Final TO declines with a reason and the tournament may be submitted again" do
        entry = submit(@spain, :player_two)
        Decline.call(by: by(:player_one), euro_event: entry, note: REASON)

        assert_equal "declined", entry.reload.state
        assert_equal 1, notices("euro_event_declined", :player_two)
        again = submit(@spain, :player_two, tournament: entry.event)
        assert_equal "with_final", again.state
        assert_equal 2, Event.where(event: entry.event).count
      end

      test "the submitter withdraws while it is not accepted" do
        entry = submit(@catalunya, :player_three)
        Withdraw.call(by: by(:player_three), euro_event: entry)

        assert_equal "withdrawn", entry.reload.state
        accepted = euro_accepted(@catalunya, tickets: 1)
        refused(:not_allowed) { Withdraw.call(by: by(:player_three), euro_event: accepted) }
      end

      test "a canceled tournament leaves the lists of live requests" do
        entry = submit(@spain, :player_two)
        entry.event.update_column(:state, Tournament.states[:canceled]) # rubocop:disable Rails/SkipsModelValidations

        assert_not_includes Event.in_circuit, entry
        refused(:tournament_gone) { Accept.call(by: by(:player_one), euro_event: entry) }
      end
    end

    class ChainRefusalsTest < ChainTestCase
      test "a regional TO never reaches the Final TO alone" do
        entry = submit(@catalunya, :player_three)

        refused(:not_allowed) { SendOn.call(by: by(:player_three), euro_event: entry) }
        refused(:not_allowed) { Accept.call(by: by(:player_one), euro_event: entry) }
        assert_equal "with_country", entry.reload.state
      end

      test "a country TO cannot act on another country's event" do
        entry = submit(@catalunya, :player_three)

        refused(:not_allowed) { SendOn.call(by: by(:player_four), euro_event: entry) }
        refused(:not_allowed) { SendBack.call(by: by(:player_four), euro_event: entry, note: REASON) }
        refused(:not_allowed) { Withdraw.call(by: by(:player_four), euro_event: entry) }
        assert_equal "with_country", entry.reload.state
      end

      test "send back and decline without ten characters are refused and change nothing" do
        entry = submit(@spain, :player_two)

        ["", "too short", " " * 30].each do |note|
          refused(:reason_required) { SendBack.call(by: by(:player_one), euro_event: entry, note: note) }
          refused(:reason_required) { Decline.call(by: by(:player_one), euro_event: entry, note: note) }
        end
        refused(:reason_too_long) { Decline.call(by: by(:player_one), euro_event: entry, note: "x" * 1001) }
        assert_equal "with_final", entry.reload.state
        assert_equal 1, entry.messages.count
        assert_equal 0, Notification.where(kind: %w[euro_event_sent_back euro_event_declined]).count
      end

      test "only the Final TO declines; a country TO sends back" do
        entry = submit(@catalunya, :player_three)

        refused(:not_allowed) { Decline.call(by: by(:player_two), euro_event: entry, note: REASON) }
        SendBack.call(by: by(:player_two), euro_event: entry, note: REASON)
        assert_equal "sent_back", entry.reload.state
      end

      test "an event cannot be submitted twice while its request is live" do
        entry = submit(@spain, :player_two)

        refused(:already_submitted) { submit(@spain, :player_two, tournament: entry.event) }
        Accept.call(by: by(:player_one), euro_event: entry)
        refused(:already_submitted) { submit(@spain, :player_two, tournament: entry.event) }
      end

      test "only one's own visible pod tournament can be submitted" do
        draft = euro_tournament(@spain, state: :draft)
        others = euro_tournament(@portugal)
        one_v_one = TournamentBuilder.build(players: 2, organizer: @spain.event_organizer, state: :registration_open,
                                            format: "one_v_one")

        [draft, others, one_v_one].each do |tournament|
          refused(:not_your_tournament) { submit(@spain, :player_two, tournament: tournament) }
        end
        refused(:not_allowed) { submit(@spain, :player_six) }
        refused(:bad_number) { submit(@spain, :player_two, tickets: 0) }
      end

      test "with the switch off the TOs submit nothing; a request on its way is still answered" do
        entry = submit(@catalunya, :player_three)
        Permissions.set!(:tos_submit_events, false)

        refused(:switched_off) { submit(@spain, :player_two) }
        SendOn.call(by: by(:player_two), euro_event: entry)
        assert_equal "with_final", entry.reload.state
      end

      test "the Final TO adds a tournament for a TO: accepted at once, out of that TO's tickets" do
        tournament = euro_tournament(@catalunya)
        Permissions.set!(:tos_submit_events, false)

        entry = Submit.call(by: by(:player_one), event: tournament, tickets: 4, on_behalf_of: @catalunya)
        assert_equal ["accepted", @catalunya, 4], [entry.state, entry.role, entry.tickets]
        refused(:no_room, 1) do
          Submit.call(by: by(:player_one), event: euro_tournament(@catalunya), tickets: 7, on_behalf_of: @catalunya)
        end
        refused(:not_allowed) do
          Submit.call(by: by(:player_two), event: euro_tournament(@catalunya), tickets: 1, on_behalf_of: @catalunya)
        end
      end

      test "a step from the wrong state is refused" do
        entry = submit(@spain, :player_two)
        Accept.call(by: by(:player_one), euro_event: entry)

        refused(:not_allowed) { Accept.call(by: by(:player_one), euro_event: entry) }
        refused(:not_allowed) { Decline.call(by: by(:player_one), euro_event: entry, note: REASON) }
        refused(:not_allowed) { Resubmit.call(by: by(:player_two), euro_event: entry) }
      end
    end
  end
end
