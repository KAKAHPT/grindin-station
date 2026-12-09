# frozen_string_literal: true

module Moxfield
  # The second lock on Moxfield's one-request-a-second rule (the first is ImportJob's concurrency limit): every call
  # takes a Postgres advisory lock, waits until `interval` seconds have passed since the last call (stored in
  # site_settings, so every process and worker sees it) and records its own time. Even two jobs running at once
  # by mistake go out one after the other, spaced.
  module Throttle
    LOCK = 7_204_915_331 # any fixed number, the same in every process
    KEY = "moxfield.last_call_at"

    mattr_accessor :sleeper, default: ->(seconds) { sleep(seconds) }

    # A call that fails (404, 429, a timeout) still records its time: the error is held until the transaction has
    # committed, or its rollback would drop the time and let the next call go out at once.
    # A block taking one argument gets the go: it opens its connection, calls go (which waits for the turn) and sends
    # at once. A block without arguments is run after the wait.
    def self.call(interval: Moxfield.interval, turn: Moxfield.turn, &block)
      failure = nil
      result =
        SiteSetting.transaction do
          SiteSetting.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK})")
          go = -> { wait_for_turn(interval, turn) }
          go.call if block.arity.zero?
          attempt(go, failure_to: ->(error) { failure = error }, &block)
        end
      raise failure if failure

      result
    end

    def self.attempt(start, failure_to:)
      yield start
    rescue StandardError => e
      failure_to.call(e)
      nil
    ensure
      SiteSetting.set(KEY, now)
    end

    def self.wait_for_turn(interval, turn)
      wait = next_start(now: now, last: SiteSetting.get(KEY).to_f, interval: interval, turn: turn) - now
      pause(wait) if wait.positive?
    end

    # The earliest moment a call may start: `interval` after the last one, then inside this site's window.
    def self.next_start(now:, last:, interval:, turn:)
      earliest = [now, last + interval].max
      return earliest if turn.nil?

      phase = (earliest - turn) % Moxfield::CYCLE
      phase < Moxfield::WINDOW ? earliest : earliest + Moxfield::CYCLE - phase
    end

    def self.now = Process.clock_gettime(Process::CLOCK_REALTIME)
    def self.pause(seconds) = sleeper.call(seconds)
  end
end
