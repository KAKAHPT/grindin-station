# frozen_string_literal: true

require "test_helper"
require "yaml"

class ProductionDeployRetryTest < ActiveSupport::TestCase
  def jobs = YAML.safe_load(Rails.root.join(".github/workflows/deploy.yml").read, aliases: true)["jobs"]

  # The staging deploy's retry (staging_deploy_retry_test.rb) for the real site: an attempt that never touched the
  # server hands over to the same job on a new machine, at most three in all, always from the production branch.
  test "an unreachable server hands the real site's deploy over to a new machine, three tries at most" do
    assert_equal %w[preflight deploy deploy_2 deploy_3], jobs.keys
    assert_equal %w[preflight deploy], jobs.dig("deploy_2", "needs")
    assert_equal %w[preflight deploy_2], jobs.dig("deploy_3", "needs")
    assert_equal "github.ref == 'refs/heads/production' && needs.deploy.outputs.unreachable == 'true'",
                 jobs.dig("deploy_2", "if")
    assert_equal "github.ref == 'refs/heads/production' && needs.deploy_2.outputs.unreachable == 'true'",
                 jobs.dig("deploy_3", "if")
    %w[deploy_2 deploy_3].each do |name|
      assert_equal "production", jobs.dig(name, "environment"), name
      assert_equal jobs.dig("deploy", "steps"), jobs.dig(name, "steps"), name
      assert_equal jobs.dig("deploy", "env"), jobs.dig(name, "env"), name
      assert_equal jobs.dig("deploy", "outputs"), jobs.dig(name, "outputs"), name
    end
  end

  test "each attempt checks the server first and retries Kamal only before the deploy lock" do
    steps = jobs.dig("deploy", "steps")
    assert_equal "Reach the server", steps.first["name"]
    assert_includes steps.first["run"], "/dev/tcp/$GS_VPS_HOST/22"
    steps.drop(1).each do |step|
      assert_includes step["if"].to_s, "steps.reach.outputs.unreachable != 'true'", step["name"]
    end

    kamal = steps.find { |step| step["name"] == "Deploy with Kamal" }["run"]
    assert_includes kamal, 'bin/kamal "$KAMAL_COMMAND"'
    assert_includes kamal, "Net::SSH::ConnectionTimeout"
    assert_includes kamal, "Acquiring the deploy lock", "a timeout after the lock is never retried"
    assert_includes kamal, '"$KAMAL_COMMAND" = deploy', "a first setup is never retried"
    assert_includes kamal, "deploy_3", "the third machine fails the run"
    discord = steps.find { |step| step["name"] == "Register the Discord bot's commands" }
    assert_includes discord["if"], "steps.kamal.outputs.unreachable != 'true'"
  end
end
