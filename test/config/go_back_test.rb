# frozen_string_literal: true

require "test_helper"
require "yaml"

# .github/workflows/go-back.yml, and who can reach the real site at all.
class GoBackWorkflowTest < ActiveSupport::TestCase
  def workflow(name) = YAML.safe_load(Rails.root.join(".github/workflows/#{name}").read, aliases: true)
  def trigger(flow) = flow["on"] || flow[true]

  def flow = @flow ||= workflow("go-back.yml")
  def steps = flow.dig("jobs", "go_back", "steps")

  test "the branch and the admin are checked before a job with the site's secrets" do
    allowed = flow.dig("jobs", "allowed")
    assert_nil allowed["environment"]
    assert_equal "${{ inputs.site == 'real' && 'production' || 'main' }}", allowed.dig("env", "BRANCH")
    assert_includes allowed["steps"].first["run"], '"$GITHUB_REF" != "refs/heads/$BRANCH"'
    admin = allowed["steps"].last
    assert_equal ["bin/admin-gate", "inputs.site == 'real'"], admin.values_at("run", "if")

    assert_equal "allowed", flow.dig("jobs", "go_back", "needs")
    # A job can be re-run alone, by someone else: it asks again before it uses a secret.
    assert_equal admin["run"], steps.second["run"]
    assert_equal admin["if"], steps.second["if"]
    assert_no_match(/secrets\./, steps.first(2).to_json)
  end

  test "it waits for that site's deploys, and a run with the wrong branch for its site stays out of their line" do
    groups = %w[deploy.yml deploy-staging.yml].map { |name| workflow(name).dig("concurrency", "group") }
    assert_equal "${{ inputs.site == 'real' && github.ref == 'refs/heads/production' && '#{groups.first}' " \
                 "|| inputs.site == 'staging' && github.ref == 'refs/heads/main' && '#{groups.last}' " \
                 "|| github.run_id }}", flow.dig("concurrency", "group")
    assert_equal false, flow.dig("concurrency", "cancel-in-progress")
  end

  # Kamal starts a new container: a secret left out here would be empty on the site after going back.
  test "it has every variable both deploys have" do
    %w[deploy.yml deploy-staging.yml].each do |name|
      env = workflow(name).dig("jobs", "deploy", "env")
      assert_equal env, flow.dig("jobs", "go_back", "env").slice(*env.keys), name
    end
  end

  test "an unreachable server hands over to a new machine, three at most" do
    jobs = flow["jobs"]
    assert_equal %w[allowed go_back go_back_2 go_back_3], jobs.keys
    { "go_back_2" => "go_back", "go_back_3" => "go_back_2" }.each do |name, before|
      assert_equal before, jobs.dig(name, "needs")
      assert_equal "needs.#{before}.outputs.unreachable == 'true'", jobs.dig(name, "if")
      assert_equal jobs["go_back"].except("needs"), jobs[name].except("needs", "if")
    end
    run = steps.find { |step| step["id"] == "back" }["run"]
    assert_includes run, '[ "$status" = 75 ] && [ "$GITHUB_JOB" != go_back_3 ]'
    assert_match(/exit "\$status"\n\z/, run)
  end

  # GitHub gives an environment's secrets only to its own branch (production: only the owner can move it). This says
  # which files ask for the real site's, and that no pull request or branch of a collaborator starts them.
  test "only the deploy and going back use the production environment, never from a pull request or another branch" do
    names = Rails.root.glob(".github/workflows/*.{yml,yaml}").map { |file| file.basename.to_s }
    real = names.select { |name| workflow(name)["jobs"].values.pluck("environment").join.include?("production") }
    assert_equal %w[deploy.yml go-back.yml], real.sort

    assert_equal %w[workflow_dispatch], trigger(flow).keys
    assert_equal %w[push workflow_dispatch], trigger(workflow("deploy.yml")).keys
    assert_equal({ "branches" => ["production"] }, trigger(workflow("deploy.yml"))["push"])
    names.each { |name| assert_not_includes trigger(workflow(name)).keys, "pull_request_target", name }
    assert(workflow("ci.yml")["jobs"].values.none? { |job| job["environment"] })
    assert_no_match(/secrets\./, Rails.root.join(".github/workflows/ci.yml").read)
  end

  test "an urgent branch is tested as it is, and its rules are checked at once without being a required check" do
    ci = workflow("ci.yml")
    assert_equal ["main", "urgent/**"], trigger(ci).dig("push", "branches")
    assert_equal ["main"], trigger(workflow("deploy-staging.yml")).dig("workflow_run", "branches"),
                 "an urgent branch does not deploy the test site"
    rules = ci.dig("jobs", "urgent_rules")
    assert_equal "github.event_name == 'push' && startsWith(github.ref, 'refs/heads/urgent/')", rules["if"]
    assert_equal 'bin/deploy-gate --early "$GITHUB_SHA"', rules["steps"].last["run"]
    assert_not_includes Rails.root.join("bin/production-gate").read, "urgent_rules"
    assert(ci["jobs"].values.none? { |job| Array(job["needs"]).include?("urgent_rules") })
  end
end
