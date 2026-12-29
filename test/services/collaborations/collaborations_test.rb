# frozen_string_literal: true

require "test_helper"

# An event's owner invites other organizer accounts to organize it together, like a circuit's
# partners. The organization accepts or declines from the bell; accepted, it shows beside the host on the event,
# the event shows on its organizer page and it counts as a circuit partner. With "also give them organizer access"
# (on by default) accepting puts its person on the event's Staff as an organizer; ending the collaboration takes
# that access away. Either side can end it at any time.
class CollaborationsTest < ActiveSupport::TestCase
  include Collaborators

  setup do
    @host = event_organizers(:standard_organizer)
    @event = TournamentBuilder.build(players: 4, organizer: @host, state: :registration_open)
    @guest = other_organizer
    @by = users(:organizer_user)
  end

  def invite(organizer = @guest, give_access: true)
    Collaborations::Invite.call(event: @event, organizer: organizer, give_access: give_access, by: @by)
  end

  test "whoever joins the staff for it was invited by name: their e-mail stays hidden" do
    Collaborations::Answer.call(collaboration: invite, accept: true, by: @guest.user)
    assert_predicate @event.event_staff.find_by!(user: @guest.user), :by_name?
  end

  test "an invitation waits, is audited and rings the organization" do
    collab = invite

    assert_predicate collab, :pending?
    assert AuditEvent.exists?(action: "event_collab_invited", subject_id: collab.id)
    assert Notification.exists?(user: @guest.user, kind: "event_collab_invited", subject: collab)
    assert_not_includes @event.collaborating_organizers, @guest
  end

  test "accepting with access: shown on the event, on the Staff as an organizer, the host is told" do
    collab = invite
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)

    assert_predicate collab.reload, :accepted?
    assert_includes @event.collaborating_organizers, @guest
    staff = @event.event_staff.find_by(user: @guest.user)
    assert_equal "organizer", staff.role
    assert_equal staff, collab.event_staff
    assert Notification.exists?(user: @by, kind: "event_collab_accepted", subject: collab)
  end

  test "accepting without access shows them but gives no Staff row" do
    collab = invite(give_access: false)
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)

    assert_includes @event.collaborating_organizers, @guest
    assert_not @event.event_staff.exists?(user: @guest.user)
  end

  test "declining shows nothing and tells the host; inviting again asks again" do
    collab = invite
    Collaborations::Answer.call(collaboration: collab, accept: false, by: @guest.user)

    assert_predicate collab.reload, :declined?
    assert Notification.exists?(user: @by, kind: "event_collab_declined", subject: collab)
    assert_empty @event.collaborating_organizers

    again = invite

    assert_equal collab.id, again.id
    assert_predicate again, :pending?
  end

  test "the host ends it: the access goes, the organization is told" do
    collab = invite
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)
    Collaborations::End.call(collaboration: collab.reload, by: @by)

    assert_predicate collab.reload, :ended?
    assert_empty @event.collaborating_organizers
    assert_not @event.event_staff.exists?(user: @guest.user)
    assert Notification.exists?(user: @guest.user, kind: "event_collab_removed", subject: collab)
  end

  test "the organization leaves: the access goes, the host is told" do
    collab = invite
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)
    Collaborations::End.call(collaboration: collab.reload, by: @guest.user)

    assert_predicate collab.reload, :ended?
    assert_not @event.event_staff.exists?(user: @guest.user)
    assert Notification.exists?(user: @by, kind: "event_collab_left", subject: collab)
  end

  test "a Staff row they had before stays when it ends" do
    staff = @event.event_staff.create!(user: @guest.user, role: "scorekeeper")
    collab = invite
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)

    assert_nil collab.reload.event_staff
    Collaborations::End.call(collaboration: collab, by: @by)

    assert EventStaff.exists?(staff.id)
  end

  test "refused: the host itself, a suspended organization, one already in, an answer twice" do
    assert_raises(Collaborations::Refused) { invite(@host) }

    suspended = other_organizer(name: "Fechada")
    suspended.update!(suspended_at: Time.current)
    assert_raises(Collaborations::Refused) { invite(suspended) }

    collab = invite
    assert_raises(Collaborations::Refused) { invite }
    Collaborations::Answer.call(collaboration: collab, accept: true, by: @guest.user)
    assert_raises(Collaborations::Refused) { invite }
    assert_raises(Collaborations::Refused) do
      Collaborations::Answer.call(collaboration: collab.reload, accept: false, by: @guest.user)
    end
  end

  test "only the invited organization answers" do
    collab = invite

    assert_raises(Collaborations::Refused) { Collaborations::Answer.call(collaboration: collab, accept: true, by: @by) }
    assert_predicate collab.reload, :pending?
  end

  test "an accepted organization counts as a circuit partner" do
    circuit = Circuit.create!(name: "Circuito", event_organizer: @host)
    @event.update!(circuit: circuit)
    Collaborations::Answer.call(collaboration: invite(give_access: false), accept: true, by: @guest.user)

    partners = Circuits::Partners.new(circuit, [@event]).partners

    assert_equal [@guest], partners.map(&:organizer)
  end
end
