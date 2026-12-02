# frozen_string_literal: true

require "test_helper"

# One Ruby everywhere (issue #268): .ruby-version is the reference (CI reads it), and the local tool file and the
# image must name the same version.
class RubyVersionTest < ActiveSupport::TestCase
  test "mise.toml and the Dockerfile name the Ruby of .ruby-version" do
    version = Rails.root.join(".ruby-version").read.strip

    assert_equal version, Rails.root.join("mise.toml").read[/^ruby = "(.+)"$/, 1]
    assert_equal version, Rails.root.join("Dockerfile").read[/^ARG RUBY_VERSION=(.+)$/, 1]
  end
end
