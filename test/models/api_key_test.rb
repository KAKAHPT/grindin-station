# frozen_string_literal: true

require "test_helper"

class ApiKeyTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  test "the key is shown once and only its digest is kept" do
    key = build_key
    token = key.make!

    assert_match(/\Ags_[A-Za-z0-9]{32}\z/, token)
    assert_equal token.last(4), key.last4
    assert_not_includes key.reload.attributes.values.map(&:to_s), token
    assert_equal key, ApiKey.for(token)
  end

  test "making it again ends the earlier one at once" do
    key = build_key
    first = key.make!
    second = key.make!

    assert_nil ApiKey.for(first)
    assert_equal key, ApiKey.for(second)
  end

  test "a key taken away or past its last day opens nothing; on its last day it does" do
    taken = build_key
    token = taken.make!
    taken.take!

    assert_nil ApiKey.for(token)
    last_day = build_key(ends_on: Time.zone.today)
    token = last_day.make!

    assert_equal last_day, ApiKey.for(token)
    travel(1.day) { assert_nil ApiKey.for(token) }
  end

  test "a suspended organizer's key stops, and works again with the access" do
    organizer = event_organizers(:standard_organizer)
    token = build_key(event_organizer: organizer).make!
    organizer.update!(suspended_at: Time.current)

    assert_nil ApiKey.for(token)
    organizer.update!(suspended_at: nil)

    assert ApiKey.for(token)
  end

  test "anything that is not a key is nobody" do
    build_key

    [nil, "", "gs_", "Basic abc", "gs_#{'a' * 31}", "gs_#{'a' * 32}\n", ["gs_"]].each do |token|
      assert_nil ApiKey.for(token)
    end
  end

  test "a blocked or removed person's key opens nothing" do
    organizer = event_organizers(:standard_organizer)
    token = build_key(event_organizer: organizer).make!
    organizer.user.update_columns(blocked_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

    assert_nil ApiKey.for(token)
    organizer.user.update_columns(blocked_at: nil, anonymized_at: Time.current) # rubocop:disable Rails/SkipsModelValidations

    assert_nil ApiKey.for(token)
  end

  test "an organizer has one row: taken away and given again, the old key stays dead" do
    organizer = event_organizers(:standard_organizer)
    key = ApiKey.give!(organizer, by: users(:admin_user))
    token = key.make!
    key.take!

    assert_nil ApiKey.for(token)
    again = ApiKey.give!(organizer, by: users(:admin_user), ends_on: 3.days.from_now.to_date)

    assert_equal key, again
    assert_nil ApiKey.for(token)
    assert_not_predicate again, :made?
    assert_equal again, ApiKey.for(again.make!)
  end

  test "giving it to who has it already changes nothing" do
    organizer = event_organizers(:standard_organizer)
    token = ApiKey.give!(organizer, by: users(:admin_user)).make!

    assert_nil ApiKey.give!(organizer, by: users(:admin_user))
    assert ApiKey.for(token)
  end

  test "one that ended by its date can be given again" do
    organizer = event_organizers(:standard_organizer)
    token = ApiKey.give!(organizer, by: users(:admin_user), ends_on: Time.zone.today).make!

    travel 2.days do
      assert ApiKey.give!(organizer, by: users(:admin_user))
      assert_nil ApiKey.for(token)
    end
  end

  test "a key taken away meanwhile is not made" do
    key = build_key
    ApiKey.find(key.id).take!

    assert_nil key.make!
    assert_not_predicate key.reload, :made?
  end

  test "it counts by day, and says the last seven" do
    key = build_key
    travel(-8.days) { key.used! }
    travel(-1.day) { 2.times { key.used! } }
    key.used!

    assert_equal 3, ApiKey.uses_in_a_week([key]).fetch(key.id)
    assert_equal Time.zone.today, key.reload.last_used_on
  end

  test "the last use is still known after its days are trimmed" do
    key = build_key
    travel(-40.days) { key.used! }
    ApiKeyUse.trim!

    assert_empty key.uses
    assert_equal 40.days.ago.to_date, key.reload.last_used_on
  end

  test "given again, nothing of the earlier key's uses is left" do
    organizer = event_organizers(:standard_organizer)
    key = ApiKey.give!(organizer, by: users(:admin_user))
    key.make!
    key.used!
    key.take!
    again = ApiKey.give!(organizer, by: users(:admin_user))

    assert_nil again.last_used_on
    assert_empty ApiKey.uses_in_a_week([again])
  end

  test "an organizer known by a long name of the person can be given one" do
    organizer = event_organizers(:standard_organizer)
    organizer.update_columns(name: nil) # rubocop:disable Rails/SkipsModelValidations
    organizer.user.update_columns(name: "a" * 100) # rubocop:disable Rails/SkipsModelValidations
    key = ApiKey.give!(organizer.reload, by: users(:admin_user))

    assert_equal ApiKey::NAME_MAX, key.name.length
    key.take!

    assert ApiKey.give!(organizer, by: users(:admin_user))
  end

  test "it needs who it is for, and a site is a full web address" do
    assert_not_predicate ApiKey.new(name: " "), :valid?
    assert_not_predicate ApiKey.new(name: "Shop", site: "javascript:alert(1)"), :valid?
    assert_not_predicate ApiKey.new(name: "Shop", site: "my shop"), :valid?
    assert_not_predicate ApiKey.new(name: "Shop", site: "ftp://shop.example"), :valid?
    assert_not_predicate ApiKey.new(name: "Shop", site: "mailto:a://b.c"), :valid?
    assert_equal "https://shop.example", ApiKey.create!(name: "Shop", site: " shop.example ").site
  end

  private

  def build_key(**attributes) = ApiKey.create!(name: "Shop", **attributes)
end
