# frozen_string_literal: true

require "test_helper"

# A verified judge applies to an event that takes judges; its owner accepts or declines.
class JudgeApplicationsTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  setup do
    @owner = users(:organizer_user)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @event.update!(accepting_judges: true, judges_wanted: 2)
    @judge = judge("Rita")
  end

  test "an application waits, is audited and rings the owner only" do
    EventStaff.create!(event: @event, user: judge("Ana"), role: "organizer")
    application = apply(message: "  I can stay all day.  ")

    assert_predicate application, :pending?
    assert_equal "I can stay all day.", application.message
    assert AuditEvent.exists?(action: "judge_application_sent", subject_id: application.id, actor_user_id: @judge.id)
    assert_equal [@owner.id], Notification.where(kind: "judge_application_received").pluck(:user_id)
    assert_equal [application], @event.judge_applications.waiting.to_a
  end

  test "who cannot apply" do
    assert_refused("not_judge") { apply(users(:player_one)) }
    assert_refused("already") { 2.times { apply } }
    assert_refused("too_long") { apply(judge("Eva"), message: "a" * 301) }

    playing = judge("Bruno")
    @event.event_participants.first.player.update_columns(user_id: playing.id) # rubocop:disable Rails/SkipsModelValidations
    assert_refused("plays") { apply(playing) }
    keeper = judge("Carla")
    EventStaff.create!(event: @event, user: keeper, role: "scorekeeper")
    assert_refused("on_staff") { apply(keeper) }
    @owner.update!(judge_since: Time.current)
    assert_refused("on_staff") { apply(@owner) }
  end

  test "an event takes judges until it has them or starts, and only while the organizer and the module say so" do
    assert_predicate @event, :takes_judges?
    2.times { |i| EventStaff.create!(event: @event, user: judge("Juiz #{i}"), role: "judge") }
    assert_not_predicate @event, :takes_judges?
    assert_refused("closed") { apply }

    @event.update!(judges_wanted: nil)
    assert_predicate @event, :takes_judges?, "no number: as many as come"
    %i[draft swiss single_elimination finished canceled].each do |state|
      @event.update_columns(state: state) # rubocop:disable Rails/SkipsModelValidations
      assert_not_predicate @event, :takes_judges?, state
    end
    @event.update_columns(state: :registration_closed) # rubocop:disable Rails/SkipsModelValidations
    assert_predicate @event, :takes_judges?
    Features.switch!(:judges, false)
    assert_not_predicate @event, :takes_judges?
    Features.switch!(:judges, true)
    @event.update!(accepting_judges: false)
    assert_not_predicate @event, :takes_judges?
  end

  test "a league takes judges while it is played too" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :play)
    league.update!(accepting_judges: true)

    assert_predicate league, :takes_judges?
    league.update_columns(state: :closing) # rubocop:disable Rails/SkipsModelValidations
    assert_not_predicate league, :takes_judges?
  end

  test "accepted: a judge on the staff, the e-mail kept hidden, audited and told" do
    application = apply
    decide(application, true)

    staff = @event.event_staff.find_by!(user: @judge)
    assert_equal ["judge", true], [staff.role, staff.by_name]
    assert_predicate application.reload, :accepted?
    assert_equal @owner, application.decided_by
    assert AuditEvent.exists?(action: "staff_added", subject_id: staff.id)
    assert_equal %w[judge_application_accepted], Notification.where(user: @judge).pluck(:kind)
    assert_refused("answered") { decide(application, false) }
  end

  test "accepted and later taken off the staff, a judge may apply again" do
    application = apply
    decide(application, true)
    @event.event_staff.find_by!(user: @judge).destroy!

    assert_equal application, apply
    assert_predicate application.reload, :pending?
  end

  test "nobody becomes a judge of an event that is over or canceled" do
    application = apply
    %i[finished canceled].each do |state|
      @event.update_columns(state: state) # rubocop:disable Rails/SkipsModelValidations
      assert_refused("closed") { decide(application.reload, true) }
    end
    assert_predicate application.reload, :pending?
  end

  test "declined: told, off the list and not asked again" do
    application = apply
    decide(application, false)

    assert_predicate application.reload, :declined?
    assert_equal %w[judge_application_declined], Notification.where(user: @judge).pluck(:kind)
    assert_empty @event.judge_applications.waiting
    assert_not EventStaff.exists?(event: @event, user: @judge)
    assert_refused("already") { apply }
  end

  test "withdrawn: off the owner's list, and may be sent again on the same row" do
    application = apply(message: "First")
    JudgeApplications::Withdraw.call(event: @event, user: @judge)

    assert_empty @event.judge_applications.waiting
    assert_refused("answered") { decide(application.reload, true) }
    assert_refused("answered") { JudgeApplications::Withdraw.call(event: @event, user: @judge) }
    assert_equal application, apply(message: "Second")
    assert_equal ["pending", "Second"], application.reload.slice(:state, :message).values
    assert_equal 1, Notification.where(kind: "judge_application_received").count, "one notice per judge"
  end

  test "accepting refuses whoever plays by now or is on the staff, and changes nothing" do
    application = apply
    @event.event_participants.first.player.update_columns(user_id: @judge.id) # rubocop:disable Rails/SkipsModelValidations
    assert_refused("they_play") { decide(application, true) }
    assert_predicate application.reload, :pending?

    other = apply(judge("Nuno"))
    EventStaff.create!(event: @event, user: other.user, role: "caster")
    assert_refused("already_staff") { decide(other, true) }
    assert_not_includes @event.judge_applications.waiting, other
  end

  test "a badge taken back or an account deleted leaves no application to answer" do
    application = apply
    @judge.update!(judge_since: nil)
    assert_empty @event.judge_applications.waiting
    assert_refused("gone") { decide(application, true) }

    Accounts::Anonymize.call(user: @judge)
    assert_not JudgeApplication.exists?(application.id)
  end

  test "the settings are kept sensible and copied with the event" do
    @event.judges_wanted = 0
    assert_not @event.valid?
    @event.judges_wanted = 21
    assert_not @event.valid?
    @event.assign_attributes(accepting_judges: false, judges_wanted: 99)
    assert_predicate @event, :valid?, "a number the form hides never stops the event from being saved"
    assert_nil @event.judges_wanted
    @event.assign_attributes(accepting_judges: true, judges_wanted: 3, judges_offer: " Lunch\r\nCoffee ")
    assert_predicate @event, :valid?
    @event.save!
    copy = Events::Copy.build(@event)
    assert_equal [true, 3, "Lunch\nCoffee"], [copy.accepting_judges, copy.judges_wanted, copy.judges_offer]
  end

  test "public judges: the head judge first, never a private profile or a removed account" do
    first, head, hidden, gone = %w[Ana Rui Zoe Gil].map { |name| judge(name) }
    [first, head, hidden, gone].each { |user| EventStaff.create!(event: @event, user: user, role: "judge") }
    EventStaff.create!(event: @event, user: judge("Leo"), role: "scorekeeper")
    @event.event_staff.find_by!(user: head).mark_head_judge!(true)
    hidden.update!(visibility: "private")
    Accounts::Anonymize.call(user: gone)

    assert_equal [head, first], @event.public_judges.map(&:user)
  end

  test "what a judge has judged counts started events only" do
    [[:finished, true], [:swiss, false], [:registration_open, false]].each do |state, head|
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: state)
      EventStaff.create!(event: event, user: @judge, role: "judge", head_judge: head)
    end

    assert_equal({ @judge.id => [2, 1] }, Judges::Record.counts([@judge.id, users(:player_one).id]))
  end

  private

  def judge(name)
    User.create!(name: name, email_address: "#{name.parameterize}@example.com", password: "password123",
                 judge_since: Time.current, judge_kind: "community", judge_country: "PT")
  end

  def apply(user = @judge, message: nil) = JudgeApplications::Apply.call(event: @event, user: user, message: message)

  def decide(application, accept) = JudgeApplications::Decide.call(application: application, accept: accept, by: @owner)

  def assert_refused(key, &block)
    assert_equal key, assert_raises(JudgeApplications::Refused, &block).message
  end
end
