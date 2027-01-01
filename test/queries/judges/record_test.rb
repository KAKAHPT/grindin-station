# frozen_string_literal: true

require "test_helper"

# The numbers of the judge view (judge profile phase 1, 2026-12-09).
class JudgesRecordTest < ActiveSupport::TestCase
  setup do
    organizer = event_organizers(:standard_organizer)
    @judge = users(:player_one)
    @started = TournamentBuilder.build(players: 6, organizer: organizer, state: :swiss)
    @finished = TournamentBuilder.build(players: 4, organizer: organizer, state: :finished)
    @draft = TournamentBuilder.build(players: 4, organizer: organizer, state: :draft)
    @other_event_as_scorekeeper = TournamentBuilder.build(players: 4, organizer: organizer, state: :swiss)
    [@started, @finished, @draft].each { |event| EventStaff.create!(event: event, user: @judge, role: "judge") }
    EventStaff.create!(event: @other_event_as_scorekeeper, user: @judge, role: "scorekeeper")
    EventStaff.find_by!(event: @finished, user: @judge).mark_head_judge!(true)
  end

  test "events of two time zones in one month are both in that month" do
    middle = Time.zone.local(Time.zone.today.year - 1, 6, 15, 12)
    @started.update!(time_zone: "Europe/Madrid", start_time: middle, end_time: middle + 5.hours)
    @finished.update!(time_zone: "America/Sao_Paulo", start_time: @started.start_time, end_time: @started.end_time)

    assert_equal 2, Judges::Record.call(@judge).months.last.last.size
  end

  test "counts only started events where the person is judge" do
    record = Judges::Record.call(@judge)

    assert_equal 2, record.events_count
    assert_equal 1, record.head_judge_count
    assert_equal([@started, @finished].map(&:id).sort, record.events.map { |row| row.event.id }.sort)
    assert_equal 6, record.largest_event
    assert_equal({ "multiplayer" => 2 }, record.plays)
    assert_equal [2, 0], [record.tournaments_count, record.leagues_count]
    assert_equal 24, record.months.size
    assert_equal [true, false], record.months.last.last.map(&:first), "the one as head judge first"
  end

  test "the formats beside the tournaments leave the leagues out" do
    league = LeagueBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :play)
    EventStaff.create!(event: league, user: @judge, role: "judge")
    record = Judges::Record.call(@judge)

    assert_equal [2, 1], [record.tournaments_count, record.leagues_count]
    assert_equal({ "multiplayer" => 2 }, record.plays)
  end

  test "a call another judge passed on counts from when it was passed" do
    now = Time.current
    call_for(@started, acknowledged_at: now - 20.minutes, closed_at: now - 5.minutes)
      .update_columns(asked_at: now - 7.minutes) # rubocop:disable Rails/SkipsModelValidations

    assert_equal 120, Judges::Record.call(@judge).ruling_seconds
  end

  test "ruling time leaves out calls closed from open and caps a call at an hour" do
    call_for(@started, acknowledged_at: 10.minutes.ago, closed_at: 5.minutes.ago)
    call_for(@started, acknowledged_at: 3.hours.ago, closed_at: 1.minute.ago)
    now = Time.current
    call_for(@started, acknowledged_at: now, closed_at: now + 0.0005)
    call_for(@other_event_as_scorekeeper, acknowledged_at: 9.minutes.ago, closed_at: 1.minute.ago)

    record = Judges::Record.call(@judge)

    assert_equal 2, record.calls_resolved
    assert_equal 3900, record.ruling_seconds
    assert_equal 1950, record.average_ruling_seconds
    assert_equal 3600, record.longest_ruling_seconds
  end

  test "penalties: given_by first, older ones from the audit, removed ones not counted" do
    Infraction.create!(infraction_attrs(@started, penalty: "warning", given_by: @judge))
    old = Infraction.create!(infraction_attrs(@started, penalty: "game_loss"))
    Audit.record("infraction_added", actor: @judge, subject: old, event: @started, penalty: "game_loss")
    gone = Infraction.create!(infraction_attrs(@started, penalty: "disqualification", given_by: @judge))
    gone.destroy

    record = Judges::Record.call(@judge)

    assert_equal({ "warning" => 1, "game_loss" => 1, "match_loss" => 0, "disqualification" => 0 }, record.penalties)
    assert_equal 2, record.penalties_total
    assert record.penalties_from_audit
  end

  test "a year narrows the list, never the totals" do
    @finished.update!(start_time: Time.zone.local(2025, 3, 1), end_time: Time.zone.local(2025, 3, 2))

    record = Judges::Record.call(@judge, year: 2025)

    assert_equal([@finished.id], record.events.map { |row| row.event.id })
    assert_equal 2, record.events_count
    assert_equal [Time.current.year, 2025], record.years
    assert_equal Date.new(2025, 3, 1), record.since
  end

  test "a judge with no judged events gets zeros and nils" do
    record = Judges::Record.call(users(:player_two))

    assert_equal 0, record.events_count
    assert_nil record.average_ruling_seconds
    assert_nil record.largest_event
    assert_nil record.since
    assert_equal 0, record.penalties_total
    assert_empty record.months
  end

  test "a running event of a suspended organizer is left out; a finished one stays" do
    suspended = EventOrganizer.create!(user: users(:player_two), name: "Gone Store", suspended_at: Time.current)
    running = TournamentBuilder.build(players: 4, organizer: suspended, state: :swiss)
    done = TournamentBuilder.build(players: 4, organizer: suspended, state: :finished)
    [running, done].each { |event| EventStaff.create!(event: event, user: @judge, role: "judge") }

    ids = Judges::Record.call(@judge).events.map { |row| row.event.id }

    assert_includes ids, done.id
    assert_not_includes ids, running.id
  end

  private

  def call_for(event, acknowledged_at:, closed_at:)
    JudgeCall.create!(event: event, reason: "Rules question", status: "closed", acknowledged_by: @judge,
                      acknowledged_at: acknowledged_at, closed_at: closed_at)
  end

  def infraction_attrs(event, penalty:, given_by: nil)
    { event: event, player: event.event_participants.first.player, kind: "game_play_errors",
      category: "missed_trigger", penalty: penalty, description: "Missed a trigger", given_by: given_by }
  end
end
