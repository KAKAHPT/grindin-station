# frozen_string_literal: true

require "test_helper"

class FeaturesTest < ActiveSupport::TestCase
  teardown { Features.settings = nil }

  test "a switch set in the admin panel wins over the file, both ways" do
    Features.settings = Features.launch
    assert_not Features.on?(:circuits)
    assert Features.on?(:fairness)

    Features.switch!(:circuits, true)
    Features.switch!(:fairness, false)

    assert Features.on?(:circuits)
    assert_not Features.on?(:fairness)
    assert Features.default?(:fairness), "the file default is still readable"
  end

  test "an unknown module still raises, switched or not" do
    assert_raises(KeyError) { Features.on?(:tournaments) }
    assert_raises(KeyError) { Features.switch!(:tournaments, true) }
  end

  test "the switches are read once per request" do
    Features.switch!(:circuits, false)
    Current.reset

    assert_queries_count(1) { 5.times { Features::NAMES.each { |name| Features.on?(name) } } }
  end
end
