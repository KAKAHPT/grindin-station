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

    def self.call(interval: Moxfield.interval)
      SiteSetting.transaction do
        SiteSetting.connection.execute("SELECT pg_advisory_xact_lock(#{LOCK})")
        wait_for_turn(interval)
        begin
          yield
        ensure
          SiteSetting.set(KEY, now)
        end
      end
    end

    def self.wait_for_turn(interval)
      wait = SiteSetting.get(KEY).to_f + interval - now
      pause(wait) if wait.positive?
    end

    def self.now = Process.clock_gettime(Process::CLOCK_REALTIME)
    def self.pause(seconds) = sleeper.call(seconds)
  end
end
