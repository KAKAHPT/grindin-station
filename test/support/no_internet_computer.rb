# frozen_string_literal: true

require "open3"

# For the tests of emergency mode's way back: a computer without internet, played by somebody who presses whatever the
# engine (offline/engine.rb, a bare Ruby process) allows. It gives what the page would send: the log and how the
# tournament ended.
class NoInternetComputer
  ENGINE = Rails.root.join("offline/engine.rb").to_s
  # Each answer at once: the next press depends on it.
  BOOT = "$stdout.sync = true; $PROGRAM_NAME = ARGV[0]; load ARGV[0]"
  RATES = { drop: 0.5, undo_drop: 0.4, correct: 0.4, undo_round: 0.15 }.freeze
  # A bad day: hardly anyone stays, and results are corrected in the cut too, with the next round already made.
  WILD = { drop: 2.5, undo_drop: 1.5, correct: 2.0, undo_round: 0.6 }.freeze

  attr_reader :actions, :id, :laptop, :state

  # at: when the internet went; each action comes some seconds after the one before.
  def initialize(event, seed:, at: 3.hours.ago, clock: 0, wild: false) # rubocop:disable Metrics/MethodLength
    @rng = Random.new(seed)
    @rates = wild ? WILD : RATES
    @event_id = event.id
    @copy = NoInternet::Snapshot.build(event)
    @id = SecureRandom.uuid
    @laptop = SecureRandom.uuid
    @time = at
    @clock = clock # how far the site's clock is ahead of this one, in milliseconds
    @actions = []
    start_engine
    @state = ask(open: { copy: @copy })["state"]
  end

  def off! = [@in, @out].each(&:close)

  # Goes on until only the last round's close is left, or for so many accepted actions.
  def play(limit: 10_000)
    left = limit
    left -= 1 while left.positive? && (action = next_action) && act(action)
    self
  end

  # false when the engine refuses it.
  def act(action)
    @time += @rng.rand(1..20)
    entry = { "do" => action.fetch("do"), **action, "at" => (@time - (@clock / 1000.0)).utc.iso8601(3) }
    answer = ask(act: entry)
    raise "the engine failed: #{answer}" if answer["error"] == "fault"
    return false unless answer["ok"]

    @state = answer["state"]
    @actions << { "n" => @actions.size + 1, **entry, "fingerprint" => answer["fingerprint"] }
  end

  def played = ask(data: true)["data"]

  def log
    { "version" => 1, "log_id" => @id, "event_id" => @event_id, "laptop" => @laptop,
      "engine" => NoInternet::Bundle.digest, "base" => @copy["fingerprint"], "clock" => @clock,
      "actions" => @actions.dup, "end" => ask(data: true)["fingerprint"] }
  end

  # As the site reads them: through JSON.
  def body = JSON.parse(JSON.generate("log" => log, "played" => played))
  def round = @state["rounds"].last

  private

  def start_engine
    env = { "PATH" => ENV.fetch("PATH"), "HOME" => Dir.home, "LANG" => "C" }
    @in, @out, = Open3.popen2(env, RbConfig.ruby, "--disable-gems", "-e", BOOT, ENGINE, unsetenv_others: true)
  end

  def ask(call)
    @in.puts(JSON.generate(call))
    @in.flush
    JSON.parse(@out.gets || raise("the engine stopped"))
  end

  def chance?(name) = @rng.rand < @rates.fetch(name) / (round["tables"].size + 2)
  def wild? = @rates == WILD
  def pick(list) = (list[@rng.rand(list.size)] if list.any?)
  def players(status) = @state["players"].select { |_, player| player["status"] == status }.keys

  def next_action = by_chance || step

  def by_chance = drop || undo_drop || correct || undo_round

  def drop
    here = players("playing")
    return unless chance?(:drop) && here.size > (wild? ? 0 : 5)

    { "do" => "drop", "player" => pick(here), "reason" => pick(%w[drop no_show]) }
  end

  def undo_drop
    gone = players("dropped")
    { "do" => "undo_drop", "player" => pick(gone) } if chance?(:undo_drop) && gone.any?
  end

  def correct
    return unless chance?(:correct) && (old = pick(corrigible))

    table = pick(old["tables"].select { |one| one["seats"].any? })
    result(old, table) if table
  end

  def corrigible = @state["rounds"].select { |round| round["closed_at"] && (wild? || round["kind"] == "swiss") }

  def undo_round
    allowed = @state.dig("can", "undo_round", "ok")
    { "do" => "undo_round", "round" => round["number"] } if chance?(:undo_round) && allowed
  end

  def step
    case @state["step"]
    when "publish", "clock", "close" then { "do" => @state["step"], "round" => round["number"] }
    when "cut" then { "do" => "cut" }
    when "results" then result(round, pick(round["tables"].select { |table| table["open"] }))
    end
  end

  def result(round, table = pick(round["tables"]))
    type = round["kind"] == "cut" ? pick(%w[Win Advance]) : pick(%w[Win Win Win Draw])
    { "do" => "result", "round" => round["number"], "table" => table["number"], "type" => type,
      "winner" => (pick(table["seats"])["player"] unless type == "Draw") }.compact
  end
end
