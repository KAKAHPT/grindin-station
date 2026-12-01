# frozen_string_literal: true

require "test_helper"
require "open3"

# bin/production-gate: the real site deploys a commit only when its five CI checks passed.
class ProductionGateTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("bin/production-gate").to_s
  GREEN = %w[lint scan_ruby scan_js test docker].map { |name| "#{name}\tcompleted\tsuccess" }

  def gate(lines) = Open3.capture2e(RbConfig.ruby, SCRIPT, stdin_data: lines.join("\n") + "\n")

  test "five green checks pass" do
    output, status = gate(GREEN + ["deploy\tcompleted\tskipped"])

    assert_predicate status, :success?, output
  end

  test "a failed check stops the deploy and is named" do
    output, status = gate(GREEN.map { |line| line.sub("test\tcompleted\tsuccess", "test\tcompleted\tfailure") })

    assert_not status.success?
    assert_includes output, "test"
  end

  test "a missing or unfinished check stops the deploy" do
    output, status = gate(GREEN.reject { |line| line.start_with?("docker") })
    assert_not status.success?
    assert_includes output, "docker"

    output, status = gate(GREEN.map { |line| line.sub("lint\tcompleted\tsuccess", "lint\tin_progress\t") })
    assert_not status.success?
    assert_includes output, "lint"
  end

  test "a check re-run to green counts as green" do
    _output, status = gate(["test\tcompleted\tfailure"] + GREEN)

    assert_predicate status, :success?
  end
end
