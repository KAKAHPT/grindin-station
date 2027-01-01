# frozen_string_literal: true

require "test_helper"
require_relative "../support/behind_each_other"

# A call passed to the head judge in the same instant as somebody else takes a step on it. Real requests on real
# connections, so no wrapping transaction; the test removes what it made.
class AskHeadAtOnceTest < ActionDispatch::IntegrationTest
  include BehindEachOther

  self.use_transactional_tests = false

  setup do
    @started = Time.current
    @players = Player.pluck(:id)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod = @round.pods.sole
    @miguel, @rui, @teresa = %w[Miguel Rui Teresa].map { |name| judge(name) }
    @event.event_staff.find_by!(user: @teresa).update!(head_judge: true)
    @call = JudgeCalls::Open.call(event: @event, pod: @pod, reason: "Rules").tap { |call| call.acknowledge!(by: @miguel) }
  end

  teardown do
    Tournament.where(created_at: @started..).find_each(&:destroy!)
    users = Player.where.not(id: @players).filter_map(&:user) + [@miguel, @rui, @teresa]
    Player.where.not(id: @players).find_each(&:destroy!)
    users.uniq.each(&:destroy!)
    [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
  end

  test "two judges ask: the first ruling stays and the head judge is told once" do
    first = device(@miguel)
    second = device(@rui)
    behind_each_other(-> { ask(first, "No") }, -> { ask(second, "Yes") })

    assert_equal "Your request went to Teresa.", first.flash[:notice]
    assert_equal "This call was passed to Teresa.", second.flash[:alert]
    assert_equal [@miguel, "No"], [@call.reload.asked_by, @call.ruling]
    assert_equal 1, Notification.where(kind: "head_judge_asked").count
  end

  test "asked as another judge resolves it: it stays with the head judge, with no time given" do
    first = device(@miguel)
    second = device(@rui)
    behind_each_other(-> { ask(first, "No") }, -> { resolve(second) })

    assert_equal "This call was passed to Teresa.", second.flash[:alert]
    assert_equal ["acknowledged", 0], [@call.reload.status, @pod.reload.extra_time]
  end

  test "resolved as the judge asks: nobody is told" do
    first = device(@rui)
    second = device(@miguel)
    behind_each_other(-> { resolve(first) }, -> { ask(second, "No") })

    assert_equal I18n.t("flash.alert.judge_call_closed"), second.flash[:alert]
    assert_equal ["closed", nil], [@call.reload.status, @call.asked_at]
    assert_equal 0, Notification.where(kind: "head_judge_asked").count
  end

  private

  def judge(name)
    User.create!(name: name, email_address: "#{SecureRandom.hex(4)}@example.com", password: "password123")
      .tap { |user| EventStaff.create!(event: @event, user: user, role: "judge") }
  end

  def device(user)
    ActionDispatch::Integration::Session.new(Rails.application).tap do |person|
      person.post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end

  def ask(person, ruling)
    person.patch ask_head_organizer_tournament_judge_call_path(@event, @call), params: { ruling: ruling }
  end

  def resolve(person)
    person.patch close_organizer_tournament_judge_call_path(@event, @call), params: { minutes: 5 }
  end
end
