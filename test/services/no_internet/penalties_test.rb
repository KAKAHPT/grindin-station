# frozen_string_literal: true

require "test_helper"
require_relative "../../support/no_internet_event"

# Penalties are given and taken back on the site only. One a player has when the internet goes stays on their seat, and
# can be taken back once the rounds played without internet are on the site.
class NoInternetPenaltiesTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  include NoInternetEvent

  setup do
    @event = running_event
    @by = users(:organizer_user)
    @round = @event.rounds.first
    @pod = @round.pods.order(:number).first
    @seats = @pod.seatings.order(:order).map(&:event_participant)
  end

  test "given before, taken back after the round came back closed: the seat takes what its table says" do
    penalty = penalise(1)
    replay(played(winner: 2)) { |fits| assert_predicate fits, :ready? }

    assert_predicate @round.reload, :past?
    assert_equal %w[Loss Penalty Win Loss], results
    Infraction.find(penalty.id).destroy!

    assert_equal %w[Loss Loss Win Loss], results
  end

  test "the same after the computer's version took the site's place" do
    penalty = penalise(1)
    body = played(winner: 2)
    Results::Apply.call(pod: @pod, type: "Win", winner: @seats[0])
    first = Result.current.find_by!(round: @round, event_participant: @seats[0])
    first.update_columns(updated_at: 1.hour.ago) # rubocop:disable Rails/SkipsModelValidations
    seen = replay(body) { flunk }.fingerprint
    keep(body, seen)

    assert_equal %w[Loss Penalty Win Loss], results
    assert_in_delta Time.current, first.reload.updated_at, 60, "it is when the result was replaced"
    Infraction.find(penalty.id).destroy!

    assert_equal %w[Loss Loss Win Loss], results
  end

  # A seat left without a result at a table that had one, as a penalty taken back left it until 2026-12-26: the others
  # keep theirs, and the table still holds the round.
  test "a seat with no result while the round is open: the computer opens it so, and its version may take over" do
    Results::Apply.call(pod: @pod, type: "Win", winner: @seats[0])
    Result.current.find_by!(round: @round, event_participant: @seats[0]).destroy!
    assert_equal [nil, "Loss", "Loss", "Loss"], results
    body = played { |computer| assert_equal("no_result", computer.round["tables"].first["open"]) }
    Registrations::Drop.call(participant: @event.event_participants.order(:id).last, by: @by)
    keep(body, replay(body) { flunk }.fingerprint)

    assert_equal [nil, "Loss", "Loss", "Loss"], results
    assert_equal body["log"]["end"], fingerprint(@event)
  end

  # What a judge did on the site meanwhile is not in the computer's version: said before it is chosen, and afterwards as
  # what has to be put right on the site, where doing it does put it right.
  test "given on the site meanwhile: the computer's version leaves it out, and says so until it is given again" do
    body = played(winner: 1)
    penalty = penalise(1)
    update = use_this_computer(body)

    assert_equal ["done", %w[Loss Win Loss Loss]], [update.state, results]
    assert_equal [{ "kind" => "penalty", "round" => 1, "player" => @seats[1].name, "site" => true,
                    "computer" => false }], penalties(update), "the page says it after the update too"
    Infraction.find(penalty.id).destroy!
    penalise(1)

    assert_equal %w[Loss Penalty Loss Loss], results
  end

  test "taken back on the site meanwhile: it comes back with the computer's version, and it says so" do
    penalty = penalise(1)
    body = played(winner: 2)
    Infraction.find(penalty.id).destroy!
    update = use_this_computer(body)

    assert_equal [{ "kind" => "penalty", "round" => 1, "player" => @seats[1].name, "site" => false,
                    "computer" => true }], penalties(update)
    assert_equal %w[Loss Penalty Win Loss], results
    penalise(1).destroy!

    assert_equal %w[Loss Loss Win Loss], results
  end

  test "a penalty both sides have, or one the site itself no longer counts, is not a difference" do
    penalise(1)
    body = played(winner: 2)
    Registrations::Drop.call(participant: @event.event_participants.order(:id).last, by: @by)

    assert_empty penalties(checked(body))
    # The win given over the penalty, as the staff could until 2026-12-26.
    Result.current.find_by!(round: @round, event_participant: @seats[1]).update!(type: "Win")

    assert_empty penalties(checked(body))
  end

  private

  def penalties(update) = update.report["differences"].select { |one| one["kind"] == "penalty" }

  def checked(body)
    update = NoInternet::Update.receive(@event, log: log(body), played: last(body), by: @by)
    NoInternet::Update.find(update.id).work
    NoInternet::Update.find(update.id).tap { |seen| assert_equal "changed", seen.state }
  end

  def use_this_computer(body)
    update = checked(body)
    update.use_this_computer!(by: @by)
    NoInternet::Update.find(update.id).tap(&:work).reload
  end

  def penalise(seat)
    Infraction.create!(player: @seats[seat].player, event: @event, pod: @pod, description: "Late", penalty: :match_loss)
  end

  def results
    here = Result.current.where(round: @round).index_by(&:event_participant_id)
    @seats.map { |seat| here[seat.id]&.type }
  end

  # winner: the seat that wins the first table; the round is then closed. Without one only the other table is played.
  def played(winner: nil)
    computer = NoInternetComputer.new(@event, seed: 1)
    yield computer if block_given?
    win(computer, 1, @seats[winner].id) if winner
    win(computer, 2, @round.pods.find_by!(number: 2).seatings.first.event_participant_id)
    assert computer.act("do" => "close", "round" => 1) if winner
    computer.body
  ensure
    computer&.off!
  end

  def win(computer, table, winner)
    assert computer.act("do" => "result", "round" => 1, "table" => table, "type" => "Win", "winner" => winner)
  end

  def replay(body, &block)
    NoInternet::Replay.new(@event.id, log: log(body), played: last(body), by: @by)
      .call(&block)
  end

  def keep(body, seen)
    NoInternet::KeepAsPlayed.new(@event.id, log: log(body), played: last(body), by: @by, seen: seen).call { nil }
  end

  def log(body) = NoInternet::Log.new(body["log"], event_id: @event.id)
  def last(body) = NoInternet::Played.new(body["played"], code: body["log"]["end"])
end
