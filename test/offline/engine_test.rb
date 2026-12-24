# frozen_string_literal: true

require "test_helper"
require_relative "laptop"

# offline/engine.rb by itself: what it refuses, that a refusal or a failure leaves no trace, and what the page is told.
# That it pairs as the site is engine_equals_site_test.rb's.
class EngineTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength -- one short test per rule
  NAMES = %w[Élio ana Zé Bruno Ângela carla 李小龍 Óscar Duarte].freeze
  FROM_A_TO_Z = %w[ana Ângela Bruno carla Duarte Élio Óscar Zé 李小龍].freeze

  setup do
    @event = TournamentBuilder.build(players: 9, organizer: event_organizers(:standard_organizer),
                                     state: :registration_closed)
    @event.update!(swiss_rounds_count: 2, top_cut_size: 4)
    @event.event_participants.zip(NAMES).each { |entry, name| entry.player.user.update!(name: name) }
    @event.update!(state: "swiss")
    @copy = NoInternet::Snapshot.build(@event)
    @calls = []
  end

  test "an afternoon: each time one next thing to do, and the last round's close is the site's" do
    steps = []
    answer = play_through { |step| steps << step }

    round = %w[publish clock results close]
    assert_equal [*round, *round, "cut", *round.first(3), "close_online"], steps.slice_when { |a, b|
      a != b
    }.map(&:first)
    assert_equal({ "ok" => false, "why" => "close_online" }, answer.dig("state", "can", "close"))
    refused = ask(*@calls, act: { do: "close", round: 3 })
    assert_equal "close_online", refused["error"]
    assert_equal answer["fingerprint"], refused["fingerprint"]
    assert_equal answer["state"], refused["state"]
  end

  test "what may not be done now is refused with a word, and changes nothing" do
    before = ask
    table = @copy["rounds"][0]["pods"][0]
    player = table["seats"][0][1]
    { { do: "close", round: 1 } => "not_published", { do: "clock", round: 1 } => "not_published",
      { do: "undo_round", round: 1 } => "first_round", { do: "publish", round: 2 } => "no_round",
      { do: "cut" } => "rounds_to_play", { do: "undo_drop", player: player } => "not_dropped",
      { do: "drop", player: SecureRandom.uuid } => "no_player", { do: "start" } => "unknown_action",
      { do: "publish", round: 1, at: "yesterday" } => "bad_time", {} => "unknown_action",
      { do: "result", round: 1, table: 1, type: "Win", winner: player } => "not_published",
      { do: "swap" } => "unknown_action", { do: "fix_table" } => "unknown_action" }.each do |action, error|
      answer = ask(act: action)
      assert_equal [false, error], answer.values_at("ok", "error"), action.to_s
      assert_equal before.values_at("fingerprint", "state"), answer.values_at("fingerprint", "state"), action.to_s
    end
  end

  # Written wrong here, it would be refused by the site at the end of the day, with everything that came after.
  test "what the site could not read afterwards is refused at once" do
    @calls << { act: { do: "publish", round: 1 } }
    seats = @copy["rounds"][0]["pods"][0]["seats"].map(&:last)
    draw = { do: "result", round: 1, table: 1, type: "Draw" }
    { { **draw, winner: seats[0] } => "winner", { do: "drop", player: seats[0], reason: "left early" } => "reason",
      { **draw, note: "late" } => "action", { do: "clock" } => "action", { do: "clock", round: "1" } => "round",
      { do: "drop", player: 7 } => "player" }.each do |action, field|
      assert_equal ["bad_action", field], ask(act: action).values_at("error", "field"), action.to_s
    end
    assert_equal "bad_time", ask(act: { **draw, at: 5 })["error"]
  end

  test "whatever it accepts, the site reads" do
    seats = @copy["rounds"][0]["pods"][0]["seats"].map(&:last)
    accepted = []
    calls = [{ do: "publish", round: 1 }, *odd_actions(seats)].map { |action| { act: action } }
    answers = Offline::Laptop.answers([opening, *calls]).drop(1)
    calls.zip(answers) do |call, answer|
      next unless answer["ok"]

      accepted << { "at" => "2026-12-24T15:42:00Z", **call[:act].stringify_keys, "n" => accepted.size + 1,
                    "fingerprint" => answer["fingerprint"] }
    end

    assert_operator accepted.size, :>, 10
    assert_operator answers.count { |answer| answer["error"] == "bad_action" }, :>, 30
    assert_empty(answers.select { |answer| answer["error"] == "fault" })
    log = { "version" => 1, "log_id" => @event.id, "event_id" => @event.id, "laptop" => @event.id,
            "engine" => NoInternet::Bundle.digest, "base" => @copy["fingerprint"], "clock" => 0, "actions" => accepted,
            "end" => accepted.last["fingerprint"] }
    assert_equal accepted.size, NoInternet::Log.new(JSON.parse(JSON.generate(log)), event_id: @event.id).size
  end

  test "no longer than the site reads" do
    bundle = JSON.parse(NoInternet::Bundle.text)
    assert bundle["files"]["services/no_internet/actions"].sub!("MAX_ACTIONS = 5000", "MAX_ACTIONS = 2")
    draw = { act: { do: "result", round: 1, table: 1, type: "Draw" } }
    answers = Offline::Laptop.answers([opening, { act: { do: "publish", round: 1 } }, draw, draw, { state: true }],
                                      bundle: JSON.generate(bundle))
    assert_equal [nil, nil, nil, "too_many_actions", nil], answers.pluck("error")
    assert_equal answers[2].except("ok", "error"), answers[3].except("ok", "error")
  end

  test "a result is one of the round's own, for somebody seated there" do
    @calls << { act: { do: "publish", round: 1 } }
    tables = @copy["rounds"][0]["pods"]
    result = { do: "result", round: 1, table: 1, type: "Win", winner: tables[0]["seats"][0][1] }
    { { table: 9 } => "no_table", { winner: tables[1]["seats"][0][1] } => "not_seated", { winner: nil } => "no_winner",
      { type: "Advance" } => "unknown_result", { type: "Loss" } => "unknown_result",
      { type: "Penalty" } => "unknown_result" }.each do |change, error|
      assert_equal error, ask(act: { **result, **change })["error"], change.to_s
    end
    assert ask(act: result)["ok"]
    answer = ask(act: { do: "close", round: 1 })
    assert_equal ["tables_open", [1, 2, 3]], answer.values_at("error", "tables")
  end

  test "a drop, twice, and its undo" do
    player = @copy["participants"][0]["id"]
    drop = { act: { do: "drop", player: player } }
    assert_equal "dropped", ask(drop).dig("state", "players", player, "status")
    assert_equal "already_dropped", ask(drop, drop)["error"]
    back = { act: { do: "undo_drop", player: player } }
    assert_equal "playing", ask(drop, back).dig("state", "players", player, "status")
  end

  test "a draw is no result in the cut" do
    play_through(until_step: "results", round: 3)
    assert_equal "draw_in_top_cut", ask(act: { do: "result", round: 3, table: 1, type: "Draw" })["error"]
  end

  # The program stops halfway through closing a round: the next round is there already, without tables.
  test "a failure halfway leaves no trace" do
    play_through(until_step: "close")
    bundle = JSON.parse(NoInternet::Bundle.text)
    pairing = bundle["files"]["jobs/tournaments/create_pods_job"]
    pairing.sub!("      sit!(byes)\n", "      sit!(byes)\n      raise 'halfway' if @round.number == 2\n")
    before = ask
    close = { act: { do: "close", round: 1 } }
    answers = Offline::Laptop.answers([opening, *@calls, close, { state: true }], bundle: JSON.generate(bundle))

    assert_equal ["fault", "RuntimeError: halfway"], answers[-2].values_at("error", "detail")
    answers.last(2).each do |after|
      assert_equal before.slice("fingerprint", "state"), after.slice("fingerprint", "state")
    end
  end

  test "opened again from the actions written down, it is where it was; another list is noticed" do
    last = play_through
    log = @log
    assert_equal last, open_with(log).except("n")

    broken = log.deep_dup
    row = broken.find { |action| action["do"] == "result" && action["type"] == "Win" }
    seats = @copy["rounds"][0]["pods"].find { |pod| pod["number"] == row["table"] }["seats"].map(&:last)
    row["winner"] = (seats - [row["winner"]]).first
    assert_equal ["log_differs", row["n"]], open_with(broken).values_at("error", "n")
  end

  test "a copy it cannot go on from is refused" do
    { { "seed" => nil } => "no_seed", { "state" => "registration_open" } => "not_running",
      { "format" => "one_v_one" } => "not_multiplayer", { "type" => "League" } => "not_multiplayer",
      { "points_win" => 3 } => "copy_differs" }.each do |change, error|
      copy = @copy.merge("event" => @copy["event"].merge(change))
      assert_equal [false, error], alone(open: { copy: copy }).values_at("ok", "error")
    end
    twice = @copy["rounds"] + [@copy["rounds"].last]
    assert_equal "round_numbers", alone(open: { copy: @copy.merge("rounds" => twice) })["error"]
    assert_equal "other_version", alone(open: { copy: @copy.merge("version" => 0) })["error"]
    assert_equal "nothing_open", alone(act: { do: "cut" })["error"]
  end

  test "the hours are the action's, and the clock starts once" do
    @calls << { act: { do: "publish", round: 1 } }
    @calls << { act: { do: "clock", round: 1, at: "2026-12-24T15:42:00.250Z" } }
    assert_equal ["2026-12-24T15:42:00.250Z", 75], ask.dig("state", "rounds", 0).values_at("started_at", "minutes")
    assert_equal "already_started", ask(act: { do: "clock", round: 1 })["error"]
  end

  test "names on paper from A to Z, whatever the accents and the machine's language" do
    names = ask.dig("state", "print", "names")
    assert_equal FROM_A_TO_Z, names.pluck("name")
    assert(names.all? { |row| row["table"] && row["seat"] })
  end

  test "later on the laptop: a fixed table is a real table, one player each" do
    first, second = @copy["participants"].pluck("id")
    fix = ->(player, table) { { act: { do: "fix_table", player: player, table: table } } }
    calls = [[first, 0], [first, -1], [first, "2"], [first, 2], [second, 2], [first, nil], [second, 2]]
    answers = Offline::Laptop.answers([opening(everything: true), *calls.map { |call| fix.call(*call) }])
    assert_equal [nil, "bad_table", "bad_table", "bad_table", nil, "table_taken", nil, nil], answers.pluck("error")
  end

  test "from the project's folder it is the same as from the bundle" do
    play_through
    assert_equal Offline::Laptop.answers([opening, *@calls]), Offline::Laptop.answers_from_disk([opening, *@calls])
  end

  private

  # Each good action, and it again with every field gone, of another kind, or one more.
  def odd_actions(seats)
    good = [{ do: "result", round: 1, table: 1, type: "Win", winner: seats[0] }, { do: "clock", round: 1 },
            { do: "result", round: 1, table: 1, type: "Draw" }, { do: "drop", player: seats[1], reason: "no_show" },
            { do: "undo_drop", player: seats[1] }, { do: "drop", player: seats[1] }]
    values = [nil, 0, 1, 1.0, "1", "Draw", "x", seats[0], [], {}, true]
    good.flat_map do |action|
      fields = action.keys + %i[reason winner table round note at n fingerprint]
      [action, *action.keys.map { |key| action.except(key) },
       *fields.uniq.product(values).map { |key, value| { **action, key => value } }]
    end
  end

  def opening(**more) = { open: { copy: @copy, **more } }

  # The answer to the last call, after those of @calls.
  def ask(*calls, **call) = Offline::Laptop.answers([opening, *@calls, *calls, *(call.any? ? [call] : [])]).last
  def alone(call) = Offline::Laptop.answers([call]).first
  def open_with(log) = Offline::Laptop.answers([opening(log: log)]).last

  # Follows the page's one next thing to the end, or to that step (of that round); @calls and @log keep what was done.
  def play_through(until_step: nil, round: nil) # rubocop:disable Metrics
    @log = []
    answer = ask
    loop do
      state = answer["state"]
      yield state["step"] if block_given?
      return answer if state["step"] == "close_online"
      return answer if state["step"] == until_step && (round.nil? || state["event"]["round"] == round)

      action = { **next_action(state), at: "2026-12-24T15:#{format('%02d', @calls.size)}:00.000Z" }
      @calls << { act: action }
      answer = ask
      assert answer["ok"], "#{action}: #{answer['error']}"
      @log << action.stringify_keys.merge("n" => @log.size + 1, "fingerprint" => answer["fingerprint"])
    end
  end

  def next_action(state)
    round = state["rounds"].last
    return { do: "cut" } if state["step"] == "cut"
    return { do: state["step"], round: round["number"] } unless state["step"] == "results"

    table = round["tables"].find { |row| row["open"] }
    { do: "result", round: round["number"], table: table["number"], type: "Win", winner: table["seats"].last["player"] }
  end
end
