# frozen_string_literal: true

require "test_helper"

# Owner, 2026-12-09: whoever is refused by a Moxfield limit 3 times in 10 minutes cannot add or refresh decks for
# 15 minutes, and the block is audited.
module Moxfield
  class GuardTest < ActiveSupport::TestCase
    setup do
      @cache = Rails.cache
      Rails.cache = ActiveSupport::Cache::MemoryStore.new
      @user = users(:player_one)
    end

    teardown { Rails.cache = @cache }

    test "three strikes in ten minutes block the player for fifteen minutes, audited once" do
      freeze_time do
        2.times { assert_nil Guard.strike!(@user) }
        assert_nil Guard.blocked_until(@user)

        assert_difference -> { AuditEvent.where(action: "moxfield_blocked").count }, 1 do
          assert_equal 15.minutes.from_now, Guard.strike!(@user)
        end
        assert_equal 15.minutes.from_now, Guard.blocked_until(@user)
        assert_equal @user, AuditEvent.where(action: "moxfield_blocked").sole.actor_user
      end
    end

    test "strikes more than ten minutes apart never add up" do
      2.times { Guard.strike!(@user) }
      travel 11.minutes
      assert_nil Guard.strike!(@user)
      assert_nil Guard.blocked_until(@user)
    end

    test "the block ends after fifteen minutes" do
      3.times { Guard.strike!(@user) }
      travel 14.minutes
      assert Guard.blocked_until(@user)
      travel 2.minutes
      assert_nil Guard.blocked_until(@user)
    end

    test "refuse answers the limit's message, then the block's with the time it ends" do
      travel_to Time.zone.local(2026, 12, 9, 20, 0, 0) do
        assert_equal "Slow down", Guard.refuse(@user, "Slow down")
        Guard.refuse(@user, "Slow down")
        assert_equal I18n.t("decks.blocked", time: "20:15"), Guard.refuse(@user, "Slow down")
      end
    end
  end
end
