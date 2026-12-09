# frozen_string_literal: true

require "test_helper"

module Moxfield
  # Owner, 2026-12-09: "1 request a second, with a margin, for everything". The real site and staging share the VPS
  # (one IP, one clock) but not a database, so each site only starts a call in its own slice of a shared cycle.
  class ThrottleTest < ActiveSupport::TestCase
    test "a call outside its site's window waits for the next window" do
      assert_in_delta 102.0, Throttle.next_start(now: 100.6, last: 0, interval: 2, turn: 0.0), 0.001
      assert_in_delta 99.1, Throttle.next_start(now: 99.1, last: 0, interval: 2, turn: 0.0), 0.001
      # 0.1 s into its window: it goes at once.
      assert_in_delta 100.6, Throttle.next_start(now: 100.6, last: 0, interval: 2, turn: 1.5), 0.001
      assert_in_delta 103.5, Throttle.next_start(now: 102.0, last: 0, interval: 2, turn: 1.5), 0.001
    end

    test "the interval since the last call comes first, then the window" do
      assert_in_delta 105.0, Throttle.next_start(now: 102.05, last: 102.05, interval: 2, turn: 0.0), 0.001
    end

    test "any call of the real site and any call of staging are at least 1.25 s apart" do
      real =
        Array.new(300) do
          Throttle.next_start(now: rand(0.0..600.0), last: 0, interval: 2, turn: Moxfield.turn_for(:real))
        end
      staging =
        Array.new(300) do
          Throttle.next_start(now: rand(0.0..600.0), last: 0, interval: 4, turn: Moxfield.turn_for(:staging))
        end
      # Every start lands in the first WINDOW (0.25 s) of its slice; the slices are 1.5 s apart in a 3 s cycle.
      gap = real.product(staging).map { |a, b| (a - b).abs }.min
      assert_operator gap, :>=, 1.25 - 0.001
    end

    test "a block that takes the go waits only when it calls it, after connecting" do
      order = []
      SiteSetting.set(Throttle::KEY, Throttle.now)
      Throttle.sleeper = ->(_seconds) { order << :wait }
      Throttle.call(interval: 5, turn: nil) do |go|
        order << :connect
        go.call
        order << :send
      end
      assert_equal %i[connect wait send], order
    ensure
      Throttle.sleeper = ->(seconds) { sleep(seconds) }
    end
  end
end
