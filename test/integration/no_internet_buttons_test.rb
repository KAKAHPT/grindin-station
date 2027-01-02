# frozen_string_literal: true

require "test_helper"
require_relative "../support/no_internet_event"

# What a button of Organizer mode checks and does is written three times: in its controller, in the computer's program
# (offline/engine.rb) and in the way back (NoInternet::SiteActions). A small tournament is played by pressing the real
# buttons, and at every press the other two must say the same. A new rule in a controller is noticed here.
class NoInternetButtonsTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength -- one method per button
  include NoInternetEvent

  setup do
    @event = running_event(players: 12, rounds: 2, cut: 10)
    @computer = NoInternetComputer.new(@event, seed: 1)
    @by = users(:organizer_user)
    sign_in(@by)
    # Making a round again deletes its tables one by one, which is not what is looked at here.
    Prosopite.raise = false
  end

  teardown do
    Prosopite.raise = true
    @computer.off!
  end

  test "the buttons, the computer and the way back say the same at every press" do # rubocop:disable Metrics/BlockLength
    first, second, third = @event.event_participants.order(:id).ids
    no("close", round: 1)
    not_offered("undo_round", round: 1) # only the site takes a start back
    not_offered("cut")
    results(1)
    yes("result", round: 1, table: 1, type: "Draw")
    yes("drop", player: first, reason: "no_show")
    yes("close", round: 1)
    no("close", round: 1)
    yes("undo_drop", player: first)
    yes("drop", player: second)
    result(1, 2, seat: 2)
    yes("undo_round", round: 2)
    result(1, 1, seat: 1)
    yes("close", round: 1)
    yes("publish", round: 2)
    yes("clock", round: 2)
    no("undo_round", round: 1)
    no("close", round: 2)
    yes("drop", player: third)
    results(2)
    yes("close", round: 2)
    yes("cut")
    yes("undo_round", round: 3)
    yes("close", round: 2)
    yes("cut")
    yes("publish", round: 3)
    no("result", round: 3, table: 1, type: "Draw")
    no("close", round: 3)
    results(3)
    yes("close", round: 3)
    result(3, 1, seat: 1)
    yes("publish", round: 4)
    results(4)
    not_offered("close", round: 4) # only the site ends a tournament
    press("close", round: 4)

    assert_predicate @event.reload, :finished?
  end

  private

  def yes(name, **fields)
    back = on_the_way_back(name, **fields)
    computer = on_the_computer(name, **fields)
    press(name, **fields)

    assert_equal [fingerprint(@event)] * 2, [computer, back], "after #{name} #{fields}"
  end

  # What the button refuses.
  def no(name, **fields)
    before = fingerprint(@event)
    press(name, **fields)

    assert_equal before, fingerprint(@event), "the button did it: #{name} #{fields}"
    not_offered(name, **fields)
  end

  # The page hides the button and its address would still do it: here the other two are stricter.
  def not_offered(name, **fields)
    assert_equal [false, false], [on_the_computer(name, **fields), on_the_way_back(name, **fields)], "#{name} #{fields}"
  end

  def results(round)
    @event.rounds.find_by(number: round).pods.order(:number).each { |pod| result(round, pod.number) }
  end

  def result(round, table, seat: 0)
    winner = pod(round, table).seatings[seat].event_participant_id
    yes("result", round: round, table: table, type: "Win", winner: winner)
  end

  # Each the tournament's code after it, or false when it was refused.
  def on_the_computer(name, **fields)
    @computer.act("do" => name, **fields.stringify_keys) && @computer.actions.last["fingerprint"]
  end

  # Tried, and undone.
  def on_the_way_back(name, **fields)
    NoInternet::SiteWrite.call(@event.id, keep: false) do
      NoInternet::SiteActions.new(@event.id, by: @by).call({ "do" => name, **fields.stringify_keys }, Time.current)
      fingerprint(@event)
    rescue *NoInternet::SiteActions::REFUSALS
      false
    end
  end

  def pod(round, table) = @event.rounds.find_by(number: round).pods.find_by(number: table)
  def press(name, **) = send(:"press_#{name}", **)

  def press_publish(round:) = change_round(round, "publish")
  def press_clock(round:) = change_round(round, "start")
  def press_close(round:) = change_round(round, "close")

  def change_round(number, action)
    patch organizer_tournament_round_path(@event, @event.rounds.find_by(number: number)),
          params: { round: { action: action } }
  end

  def press_undo_round(round:)
    delete organizer_tournament_round_path(@event, @event.rounds.find_by(number: round))
  end

  def press_cut
    patch organizer_tournament_path(@event), params: { tournament: { state: "single_elimination" } }
  end

  def press_result(round:, table:, type:, winner: nil)
    pod = pod(round, table)
    post organizer_tournament_round_pod_results_path(@event, pod.round, pod),
         params: { result: { type: type, event_participant_id: winner }, confirm: "1" }
  end

  def press_drop(player:, reason: nil)
    patch drop_organizer_tournament_event_participant_path(@event, player), params: { reason: reason }.compact
  end

  def press_undo_drop(player:)
    patch organizer_tournament_event_participant_path(@event, player), params: { event_participant: { dropped: false } }
  end
end
