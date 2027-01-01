# frozen_string_literal: true

require "test_helper"
require_relative "../support/behind_each_other"

# Marks put on tables in the same instant. Real requests on real connections, so no wrapping transaction; the test
# removes what it made.
class JudgeMarksAtOnceTest < ActionDispatch::IntegrationTest
  include BehindEachOther

  self.use_transactional_tests = false

  setup do
    @started = Time.current
    @players = Player.pluck(:id)
    @event = TournamentBuilder.build(players: 8, organizer: event_organizers(:standard_organizer))
    @round = @event.rounds.create!(type: SwissRound, number: 1)
    @round.update!(published: true, started_at: Time.current)
    @pod, @other = @round.pods.order(:number).to_a
  end

  teardown do
    Tournament.where(created_at: @started..).find_each(&:destroy!)
    users = Player.where.not(id: @players).filter_map(&:user)
    Player.where.not(id: @players).find_each(&:destroy!)
    users.each(&:destroy!)
    [Notification, AuditEvent, Session].each { |model| model.where(created_at: @started..).delete_all }
  end

  test "one judge at two tables from two devices stays at the later one" do
    phone, computer = Array.new(2) { judge }
    behind_each_other(-> { watch(phone, @pod) }, -> { watch(computer, @other) }, table: [@pod, @other])

    assert_equal([303, 303], [phone, computer].map { |device| device.response.status })
    assert_equal 1, JudgeMark.open.count
    assert_equal 2, JudgeMark.count
  end

  test "two judges say nobody is at the table: it is said once and its players are told once" do
    other = User.create!(name: "Rui", email_address: "rui@example.com", password: "password123")
    EventStaff.create!(event: @event, user: other, role: "judge")
    first = judge
    second = judge(other)
    behind_each_other(-> { nobody(first) }, -> { nobody(second) })

    assert_nil first.flash[:alert]
    assert_match "already said nobody is at that table", second.flash[:alert]
    assert_equal [1, 4], [JudgeMark.count, Notification.where(kind: "table_result_missing").count]
  ensure
    @event.event_staff.destroy_all
    other&.destroy!
  end

  test "the table's result arrives as a judge goes to it" do
    staff, late = Array.new(2) { judge }
    behind_each_other(-> { result(staff) }, -> { watch(late, @pod) })

    assert_equal "That table is not being played any more.", late.flash[:alert]
    assert_equal 0, JudgeMark.count
  end

  test "a round undone as a judge changes table: both get their answer" do
    event = TournamentBuilder.build(players: 12, organizer: event_organizers(:standard_organizer))
    first, last = [1, 2].map { |number| event.rounds.create!(type: SwissRound, number: number) }
    # Not closed as the page does it, which would go on to the next round.
    first.update_columns(published: true, finished_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    last.update!(published: true, started_at: Time.current)
    # In the order in which the round takes them away.
    watched, held, free = last.pods.to_a
    organizer, moving = Array.new(2) { judge }
    moving.post organizer_tournament_judge_marks_path(event), params: { pod_id: watched.id }

    behind_each_other(-> { organizer.delete organizer_tournament_round_path(event, last) },
                      -> { moving.post organizer_tournament_judge_marks_path(event), params: { pod_id: free.id } },
                      table: held)
    assert_equal([302, 303], [organizer, moving].map { |device| device.response.status })
    assert_equal [first.id], event.rounds.ids
    assert_empty JudgeMark.all
  end

  private

  def watch(person, pod) = person.post(organizer_tournament_judge_marks_path(@event), params: { pod_id: pod.id })

  def nobody(person)
    person.post organizer_tournament_judge_marks_path(@event), params: { pod_id: @pod.id, kind: "nobody" }
  end

  def result(person)
    person.post organizer_tournament_round_pod_results_path(@event, @round, @pod),
                params: { result: { type: "Win", event_participant_id: @pod.event_participants.first.id } }
  end

  def judge(user = users(:organizer_user).tap { |person| person.update!(password: "password123") })
    ActionDispatch::Integration::Session.new(Rails.application).tap do |person|
      person.post session_path, params: { session: { email_address: user.email_address, password: "password123" } }
    end
  end
end
