# frozen_string_literal: true

require "test_helper"
require "yaml"

class StagingDeployRetryTest < ActiveSupport::TestCase
  def jobs = YAML.safe_load(Rails.root.join(".github/workflows/deploy-staging.yml").read, aliases: true)["jobs"]

  # Since 2026-12-11 about one GitHub machine in three cannot reach the server (Hostinger drops the connection): an
  # attempt that never touched the server hands over to the same job on a new machine, at most three in all.
  test "an unreachable server hands the staging deploy over to a new machine, three tries at most" do
    assert_equal %w[preflight deploy deploy_2 deploy_3], jobs.keys
    assert_equal %w[preflight deploy], jobs.dig("deploy_2", "needs")
    assert_equal %w[preflight deploy_2], jobs.dig("deploy_3", "needs")
    assert_equal "needs.deploy.outputs.unreachable == 'true'", jobs.dig("deploy_2", "if")
    assert_equal "needs.deploy_2.outputs.unreachable == 'true'", jobs.dig("deploy_3", "if")
    %w[deploy_2 deploy_3].each do |name|
      assert_equal jobs.dig("deploy", "steps"), jobs.dig(name, "steps"), name
      assert_equal jobs.dig("deploy", "env"), jobs.dig(name, "env"), name
    end
    steps = jobs.dig("deploy", "steps")
    assert_equal "Reach the server", steps.first["name"]
    assert_includes steps.first["run"], "/dev/tcp/$GS_VPS_HOST/22"
    kamal = steps.find { |step| step["name"] == "Deploy with Kamal" }["run"]
    assert_includes kamal, "Net::SSH::ConnectionTimeout"
    assert_includes kamal, "Acquiring the deploy lock", "a timeout after the lock is never retried"
    assert_includes kamal, "deploy_3", "the third machine fails the run"
  end
end
