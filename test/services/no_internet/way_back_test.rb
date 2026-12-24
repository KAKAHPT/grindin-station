# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_computer"
require_relative "../../offline/afternoon"

# Whole tournaments: online to some moment, then without internet on the engine, then brought back to the site.
#   NO_INTERNET_SEED=7 NO_INTERNET_COUNT=60 bin/rails test test/services/no_internet/way_back_test.rb
class NoInternetWayBackTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one method per story
  include ActiveJob::TestHelper

  FIRST = ENV.fetch("NO_INTERNET_SEED", 1).to_i
  COUNT = ENV.fetch("NO_INTERNET_COUNT", 6).to_i
  # How often each story was really told, when asked for more tournaments than usual.
  TOLD = Hash.new(0)
  Minitest.after_run { puts TOLD.sort.to_h } if ENV["NO_INTERNET_COUNT"]
  # What somebody may do online meanwhile that the computer does not know.
  MEANWHILE = {
    drop: lambda { |event|
      Registrations::Drop.call(participant: event.event_participants.enrolled.order(:id).last, by: nil)
    },
    fixed_table: lambda { |event|
      event.event_participants.enrolled.where(fixed_table: nil).order(:id).last.update!(fixed_table: 90)
    },
    round_goes_on: lambda do |event|
      round = event.rounds.max_by(&:number)
      next if round.past?

      round.update!(published: true)
      round.pods.order(:number).each do |pod|
        next if pod.finished?

        Results::Apply.call(pod: pod, type: "Win", winner: pod.seatings.first.event_participant)
        pod.clear_report_state!
      end
      round.update!(finished_at: Time.current)
    end
  }.freeze

  setup do
    @organizer = event_organizers(:standard_organizer)
    @by = users(:organizer_user)
  end

  (FIRST...(FIRST + COUNT)).each do |seed|
    test "tournament #{seed}: played on without internet, then the site has it all" do
      event = online(seed)
      computer = NoInternetComputer.new(event, seed: seed, wild: (seed % 3).zero?)
      half = computer.play(limit: 1 + (seed * 7 % 40)).body
      whole = computer.play(limit: 300).body
      computer.off!
      skip "over before the internet went" if whole["log"]["actions"].empty?

      TOLD["actions"] += whole["log"]["actions"].size
      whole["log"]["actions"].each { |action| TOLD["did #{action['do']}"] += 1 }
      [half, whole].each { |body| assert_can_be_chosen(event, body) }
      on_its_own { straight(event, whole) }
      on_its_own { cut_in_the_middle(event, whole) }
      on_its_own { half_then_whole(event, half, whole) }
      on_its_own { changed_meanwhile(event, whole, MEANWHILE.keys[seed % MEANWHILE.size]) }
      on_its_own { other_tables(event, whole) }
    end
  end

  # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength -- each story reads from top to bottom
  private

  # Started, some rounds played, and the next one left at any point.
  def online(seed)
    rng = Random.new(seed)
    wants = ENV["PLAYERS"] ? { players: ENV["PLAYERS"].to_i } : {}
    afternoon = Offline::Afternoon.new(seed, organizer: @organizer, rates: { copy: 0 }, **wants)
    afternoon.start!
    rng.rand(0..3).times { afternoon.send(:play_round) unless afternoon.instance_variable_get(:@over) }
    begin_next(afternoon, rng)
    hours_ago(afternoon.event)
  end

  def begin_next(afternoon, rng)
    round = afternoon.latest
    return if round.finished_at || round.published || rng.rand > 0.7

    afternoon.publish!
    afternoon.tables.each { |pod| afternoon.result!(round, pod, "Win") if rng.rand < 0.4 }
  end

  # The internet went three hours ago.
  def hours_ago(event)
    %w[started_at finished_at].each do |column|
      event.rounds.where.not(column => nil).update_all(column => 4.hours.ago) # rubocop:disable Rails/SkipsModelValidations
    end
    event.update_columns(created_at: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
    event
  end

  # Each story begins from the same moment.
  def on_its_own
    ActiveRecord::Base.transaction(requires_new: true) do
      yield
      raise ActiveRecord::Rollback
    end
    clear_enqueued_jobs
  end

  def replay(event, body, done: nil)
    log = NoInternet::Log.new(body["log"], event_id: event.id)
    NoInternet::Replay.new(event.id, log: log, played: NoInternet::Played.new(body["played"], code: log.end), by: @by,
                                     done: done)
  end

  def data(event) = NoInternet::Fingerprint.data(event)

  # Whatever the rules let happen on the computer may take the site's place, when a person chooses it.
  def assert_can_be_chosen(event, body)
    played = NoInternet::Played.new(body["played"], code: body["log"]["end"])

    assert_nil played.problem(event, data(event))
  end

  # Every row of the event, but for the time it was written.
  def rows(event)
    rounds = Round.where(event_id: event.id)
    [Event.where(id: event.id), EventParticipant.where(event_id: event.id), rounds, Pod.where(round_id: rounds.ids),
     Seating.joins(:pod).where(pods: { round_id: rounds.ids }), Result.where(round_id: rounds.ids),
     StandingsSnapshot.where(event_id: event.id), AuditEvent.where(event_id: event.id), Notification.all]
      .map { |list| list.order(:id).map(&:attributes) }
  end

  def assert_as_played(event, body)
    assert_equal body["played"], data(event)
    assert_equal body["log"]["end"], NoInternet::Fingerprint.of(event)
  end

  def straight(event, body)
    before = rows(event)
    clear_enqueued_jobs
    outcome = replay(event, body).check

    assert_equal ["ready", 0, []], [outcome.state, outcome.position, outcome.differences]
    assert_equal before, rows(event), "a try wrote something"

    notices = Notification.count
    outcome = replay(event, body).call { |fits| assert_predicate fits, :ready? }

    assert_equal "ready", outcome.state
    assert_as_played(event, body)
    assert_hours(event, body)
    assert_snapshots(event)
    assert_equal notices, Notification.count
    assert_no_enqueued_jobs

    after = rows(event)

    assert_equal "up_to_date", replay(event, body, done: body["log"]["actions"].size).call { nil }.state
    assert_equal after, rows(event), "the second time wrote something"
  end

  def assert_hours(event, body)
    timed = body["log"]["actions"].select { |action| action["do"].in?(%w[clock close]) }
    timed.group_by { |action| action.values_at("do", "round") }
      .each do |(name, number), actions|
        round = event.rounds.find_by(number: number)
        time = name == "clock" ? round&.started_at : round&.finished_at
        assert_includes actions.map { |action| Time.iso8601(action["at"]) }, time if time
      end
  end

  # One for each closed swiss round.
  def assert_snapshots(event)
    closed = event.rounds.where(type: "SwissRound").where.not(finished_at: nil).order(:number).pluck(:number)

    assert_equal closed, StandingsSnapshot.where(event_id: event.id).distinct.order(:round_number).pluck(:round_number)
  end

  # The machine stops with everything done but not yet saved.
  def cut_in_the_middle(event, body)
    before = rows(event)
    assert_raises(Interrupt) { replay(event, body).call { raise Interrupt } }
    assert_equal before, rows(event)
    replay(event, body).call { nil }

    assert_as_played(event, body)
  end

  # Internet for a moment, and then again without: the same log, longer.
  def half_then_whole(event, half, whole)
    replay(event, half).call { nil }

    assert_as_played(event, half)
    done = half["log"]["actions"].size
    outcome = replay(event, whole, done: done).call { nil }

    assert_equal done, outcome.position
    assert_as_played(event, whole)
  end

  def changed_meanwhile(event, body, kind)
    MEANWHILE.fetch(kind).call(event)
    event = Tournament.find(event.id)
    return if NoInternet::Fingerprint.of(event).in?([body["log"]["base"], *body["log"]["actions"].pluck("fingerprint")])

    before = rows(event)
    outcome = replay(event, body).call { flunk }

    assert_equal "changed", outcome.state, kind
    TOLD["changed: #{kind}"] += 1
    assert_predicate outcome.differences, :any?
    assert_equal before, rows(event)
    return use_this_computer(event, body, outcome) unless event.finished?

    # Points and rankings are given: only reopening it, by hand, comes before this.
    refused = assert_raises(NoInternet::KeepAsPlayed::Impossible) { use_this_computer(event, body, outcome) }

    assert_equal "finished", refused.message
  end

  # The site would seat somebody else: here the computer's own word is what differs, with every code made to fit.
  def other_tables(event, body)
    body = with_a_swap(body) or return
    before = rows(event)
    outcome = replay(event, body).call { flunk }

    assert_equal "different", outcome.state
    TOLD["different"] += 1
    assert_equal "seats", outcome.differences.first["kind"], outcome.differences.first.to_s
    assert_equal before, rows(event)
    use_this_computer(event, body, outcome)
  end

  # Two players of the last round change places, when a close made that round.
  def with_a_swap(body)
    body = body.deep_dup
    last = body["played"]["rounds"].last
    made = body["log"]["actions"].rindex { |action| action["do"] == "close" && action["round"] == last["number"] - 1 }
    one, two = last["tables"].first(2)
    return if made.nil? || two.nil? || last["type"] != "SwissRound"

    ids = [one["seats"].first, two["seats"].first]
    swap = ->(id) { { ids.first => ids.last, ids.last => ids.first }.fetch(id, id) }
    last["tables"].each { |table| table["seats"].map!(&swap) }
    last["results"].transform_keys!(&swap)
    signed(body, from: made)
  end

  # The codes a computer that paired like that would have sent.
  def signed(body, from:)
    # In the order the code asks for: the swap moved the results.
    body["played"] = NoInternet::Played.allocate.send(:put_in_order, body["played"])
    actions = body["log"]["actions"]
    actions.drop(from).each { |action| action["fingerprint"] = Digest::SHA256.hexdigest(action["fingerprint"]) }
    actions.last["fingerprint"] = body["log"]["end"] = NoInternet::Fingerprint.digest(body["played"])
    body
  end

  def use_this_computer(event, body, outcome)
    log = NoInternet::Log.new(body["log"], event_id: event.id)
    played = NoInternet::Played.new(body["played"], code: log.end)
    same = event.rounds.order(:number).ids.first(same_rounds(event, body))
    clear_enqueued_jobs
    before = NoInternet::Snapshot.build(event).except("taken_at")
    saved = nil
    NoInternet::KeepAsPlayed.new(event.id, log: log, played: played, by: @by, seen: outcome.fingerprint).call { |keep| saved = keep.site_before }

    assert_equal before, saved.except("taken_at")
    assert_as_played(event, { "played" => played.data, "log" => body["log"] })
    assert_equal same, event.rounds.order(:number).ids.first(same.size), "a round that was the same was made again"
    assert_equal event.rounds.count, Event.find(event.id).rounds_count
    assert_snapshots(event)
    assert_no_enqueued_jobs
  end

  def same_rounds(event, body)
    data(event)["rounds"].zip(body["played"]["rounds"]).take_while { |site, computer| site == computer }.size
  end
  # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/MethodLength
end
