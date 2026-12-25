# frozen_string_literal: true

require "test_helper"

class StagingTest < ActiveSupport::TestCase
  def with_env(vars)
    previous = vars.keys.index_with { |key| ENV.fetch(key, nil) }
    vars.each { |key, value| ENV[key] = value }
    yield
  ensure
    previous.each { |key, value| ENV[key] = value }
  end

  test "on only when GS_STAGING is exactly 1" do
    with_env("GS_STAGING" => "1") { assert_predicate Staging, :on? }
    [nil, "0", "false", "true", ""].each do |value|
      with_env("GS_STAGING" => value) { assert_not Staging.on?, value.inspect }
    end
  end

  test "the password comes from STAGING_PASSWORD" do
    with_env("STAGING_PASSWORD" => "correct-horse-staple") { assert_equal "correct-horse-staple", Staging.password }
    with_env("STAGING_PASSWORD" => nil) { assert_equal "", Staging.password }
  end

  # The Stream Kit shows as available soon there too, until its release (owner, 2026-12-25).
  test "staging turns every module on, but the Stream Kit's release" do
    with_env("GS_STAGING" => "1") do
      Features.settings = nil
      assert_equal([:stream_kit_open], Features::NAMES.reject { |name| Features.on?(name) })
      assert Features.on?(:organizers)
    end
  ensure
    Features.settings = nil
  end
  # db:prepare seeds a fresh database; the sample data need test files that are not in the image and use a known
  # weak password, so the test site starts empty (the testers build their own data).
  test "seeds do nothing on the test site" do
    with_env("GS_STAGING" => "1") do
      assert_no_difference(-> { User.count }) { load Rails.root.join("db/seeds.rb").to_s }
    end
  end
end
