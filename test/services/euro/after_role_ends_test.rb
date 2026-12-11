# frozen_string_literal: true

require "test_helper"

module Euro
  # What is left when a TO's role ends (removed, or their account deleted): nothing stays stranded, and the
  # tickets they no longer use go back to the country.
  class AfterRoleEndsTest < ActiveSupport::TestCase
    include EuroTickets

    REASON = "This player already told us they cannot travel."

    setup do
      @final = euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @catalunya = euro_regional_to(users(:player_three), parent: @spain)
      euro_seats(100)
      euro_pool("ES", 30)
      @catalunya.update!(tickets: 10)
      @entry = euro_finished(@catalunya, tickets: 3)
      @placed = euro_placed(@entry)
    end

    def refused(reason, &block)
      assert_equal reason, assert_raises(Refused, &block).reason
    end

    def final = euro_access(users(:player_one))

    test "a TO with tickets waiting for approval is not removed" do
      euro_give(@entry, :player_three, *@placed.first(3))

      assert_equal :has_tickets_to_approve, Roles::Remove.call(by: users(:admin_user), role: @catalunya)
      assert_predicate @catalunya.reload, :active?
    end

    test "once a TO's account is gone the Final TO gives and closes their finished event's tickets" do
      Roles::EndAll.call(user: users(:player_three))

      tickets = Tickets::Give.call(by: final, euro_event: @entry, participant_ids: [@placed[0].id])
      assert_equal %w[given], tickets.map(&:state)

      Tickets::Close.call(by: final, euro_event: @entry)
      assert_equal 1, @entry.reload.tickets
    end

    test "the Final TO still cannot give for a TO who is there, nor the country TO for one who left" do
      refused(:not_allowed) { Tickets::Give.call(by: final, euro_event: @entry, participant_ids: [@placed[0].id]) }

      Roles::EndAll.call(user: users(:player_three))
      refused(:not_allowed) do
        Tickets::Give.call(by: euro_access(users(:player_two)), euro_event: @entry, participant_ids: [@placed[0].id])
      end
    end

    test "once a TO's account is gone the Final TO asks to release their qualified player" do
      ticket = euro_qualified(@entry, :player_three)
      Roles::EndAll.call(user: users(:player_three))

      change = TicketChanges::Ask.call(by: final, ticket: ticket, kind: "release", note: REASON)

      assert_equal "with_final", change.state
      assert_equal @final.id, change.role_id
    end

    test "tickets a removed regional TO's event closes go back to the country" do
      Roles::EndAll.call(user: users(:player_three))
      assert_equal 3, Ledger.new.committed("ES")

      Tickets::Close.call(by: final, euro_event: @entry)

      assert_equal 0, Ledger.new.committed("ES")
      assert_equal 30, Ledger.new.pool_free("ES")
    end

    test "a share is never set for a TO who was removed meanwhile" do
      stale = Role.find(@catalunya.id)
      Roles::EndAll.call(user: users(:player_three))

      refused(:not_allowed) { Tickets::SetShare.send(:write, final, stale.reload, 12) }
    end

    test "an unfinished event of a suspended organizer is not public, and is not submitted" do
      coming = euro_accepted(@spain, tickets: 2)
      assert_includes Circuit.new.events, coming

      @spain.event_organizer.update!(suspended_at: Time.current)

      assert_not_includes Circuit.new.events, coming
      assert_includes Circuit.new.events, @entry
      assert_not Chain.submittable?(euro_tournament(@spain), @spain)
    end

    test "sending a request again respects the TOs' switch" do
      asked = Events::Submit.call(by: euro_access(users(:player_two)), event: euro_tournament(@spain), tickets: 2)
      Events::SendBack.call(by: final, euro_event: asked, note: "Please check the date of this event again.")
      Permissions.set!(:tos_submit_events, false)

      refused(:switched_off) { Events::Resubmit.call(by: euro_access(users(:player_two)), euro_event: asked) }
    end

    test "a Final TO whose organizer account is suspended opens nothing" do
      organizer = euro_organizer(users(:player_one))
      assert_equal [@final], Role.for(users(:player_one))

      organizer.update!(suspended_at: Time.current)

      assert_empty Role.for(users(:player_one))
    end
  end
end
