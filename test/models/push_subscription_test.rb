# frozen_string_literal: true

require "test_helper"

class PushSubscriptionTest < ActiveSupport::TestCase
  include PushDevices

  IPHONE = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 Mobile/15E148"

  def register(user, endpoint: push_address, **keys)
    PushSubscription.register(user: user, endpoint: endpoint, user_agent: IPHONE,
                              p256dh: P256DH, auth: AUTH, locale: "pt", **keys)
  end

  test "a phone given to another person becomes theirs" do
    first = register(users(:player_one), endpoint: push_address("same"))
    again = register(users(:player_two), endpoint: push_address("same"))
    assert_equal first, again
    assert_equal [users(:player_two), "iPhone", "pt"], [again.user, again.device, again.locale]
  end

  test "an address that is no push service's, or broken keys, are refused" do
    [{ endpoint: "https://example.com/x" }, { p256dh: Push.encode("\4#{'x' * 64}") }, { p256dh: "?" },
     { auth: "short" }, { locale: "xx" }].each do |values|
      assert_raises(ActiveRecord::RecordInvalid, values.inspect) { register(users(:player_one), **values) }
    end
  end

  test "the oldest device goes when there are more than ten" do
    first = register(users(:player_one))
    travel 1.minute
    10.times { register(users(:player_one)) }
    assert_equal 10, users(:player_one).push_subscriptions.count
    assert_not PushSubscription.exists?(first.id)
  end
end
