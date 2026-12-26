# frozen_string_literal: true

require "test_helper"
require "erb"
require "yaml"

# The test site (staging.grindin.cedhpt.com): its own Kamal service on the same VPS, its own database role, never the
# real site's databases, mail or sign-in providers.
class StagingDeployConfigTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  STAGING_SECRETS = %w[
    SECRET_KEY_BASE STAGING_PASSWORD PRIMARY_DATABASE_URL CACHE_DATABASE_URL QUEUE_DATABASE_URL CABLE_DATABASE_URL
    MOXFIELD_USER_AGENT VAPID_PRIVATE_KEY
    DISCORD_BOT_TOKEN DISCORD_APPLICATION_ID DISCORD_PUBLIC_KEY CONVOKE_API_KEY DISCORD_CLIENT_ID DISCORD_CLIENT_SECRET
  ].freeze

  def config(extra: nil)
    previous = %w[GS_VPS_HOST GS_DOMAIN GS_EXTRA_DOMAINS GS_REDIRECT_FROM].index_with { |key| ENV.fetch(key, nil) }
    ENV["GS_VPS_HOST"] = "198.51.100.7"
    ENV["GS_DOMAIN"] = "staging.gs.example.test"
    ENV["GS_EXTRA_DOMAINS"] = extra
    ENV["GS_REDIRECT_FROM"] = extra
    YAML.safe_load(ERB.new(Rails.root.join("config/deploy.staging.yml").read).result)
  ensure
    previous.each { |key, value| ENV[key] = value }
  end

  # config/<file>.yml as production reads it, with these variables.
  def settings(file, variables)
    before = variables.keys.index_with { |key| ENV.fetch(key, nil) }
    variables.each { |key, value| ENV[key] = value }
    YAML.safe_load(ERB.new(Rails.root.join("config/#{file}.yml").read).result, aliases: true)["production"]
  ensure
    before.each { |key, value| ENV[key] = value }
  end

  def secrets = Rails.root.join(".kamal/secrets.staging").read

  # deploy-staging.yml repeats its deploy job through YAML anchors (deploy_2, deploy_3), as GitHub Actions allows.
  def workflow(name) = YAML.safe_load(Rails.root.join(".github/workflows/#{name}").read, aliases: true)

  test "a separate service on the same host, with its own volume, domain, memory cap and no accessories" do
    production = YAML.safe_load(ERB.new(Rails.root.join("config/deploy.yml").read).result)

    assert_equal "grindin-station-staging", config["service"]
    assert_equal production["image"], config["image"]
    assert_equal production["registry"], config["registry"]
    assert_equal ".kamal/secrets.staging", config["secrets_path"]
    assert_equal ["198.51.100.7"], config.dig("servers", "web", "hosts")
    assert_predicate config.dig("servers", "web", "options", "memory"), :present?
    assert_operator config.dig("servers", "web", "options", "cpus").to_f, :<=, 0.5, "the real site keeps half the CPU"
    assert_equal ["staging.gs.example.test"], config.dig("proxy", "hosts")
    assert_equal "/up", config.dig("proxy", "healthcheck", "path")
    assert_equal ["grindin_staging_storage:/rails/storage"], config["volumes"]
    assert_nil config["accessories"], "staging must never boot or reboot the shared Postgres"
  end

  # A second address (owner, 2026-12-22: grindinstation.gg), each with its own certificate; GS_DOMAIN stays the main.
  test "extra addresses are served beside the main one" do
    extra = config(extra: " staging.gs.example.gg , ,staging.other.test")
    assert_equal ["staging.gs.example.test", "staging.gs.example.gg", "staging.other.test"], extra.dig("proxy", "hosts")
    assert_equal true, extra.dig("proxy", "ssl")
    assert_equal "staging.gs.example.test", extra.dig("env", "clear", "GS_DOMAIN")
    assert_equal "staging.gs.example.gg,staging.other.test", extra.dig("env", "clear", "GS_EXTRA_DOMAINS")
    assert_equal "", config.dig("env", "clear", "GS_EXTRA_DOMAINS")
    assert_equal "staging.gs.example.gg,staging.other.test", extra.dig("env", "clear", "GS_REDIRECT_FROM")

    deploy = workflow("deploy-staging.yml").dig("jobs", "deploy", "env")
    assert_equal "${{ vars.GS_EXTRA_DOMAINS }}", deploy["GS_EXTRA_DOMAINS"]
    assert_equal "${{ vars.GS_REDIRECT_FROM }}", deploy["GS_REDIRECT_FROM"]
  end

  # The Grindin bot is tried on the test site with its own Discord application (2026-12-14): those keys are
  # the staging environment's own secrets, never the real site's.
  test "only the staging switch and its own secrets: no mail, no Google, no master key" do
    assert_equal STAGING_SECRETS.sort, config.dig("env", "secret").sort
    assert_equal "1", config.dig("env", "clear", "GS_STAGING")
    assert_equal "staging.gs.example.test", config.dig("env", "clear", "GS_DOMAIN")
    assert_equal true, config.dig("env", "clear", "SOLID_QUEUE_IN_PUMA")

    defined = secrets.scan(/^([A-Z][A-Z0-9_]*)=/).flatten
    assert_empty (config.dig("env", "secret") + config.dig("registry", "password")) - defined
    %w[SMTP GOOGLE RAILS_MASTER_KEY POSTGRES_APP_PASSWORD POSTGRES_PASSWORD JARVIS].each do |name|
      assert_no_match(/#{name}/, secrets, "#{name} must not reach the test site")
    end
  end

  test "the test site connects as grindin_staging to the staging databases only" do
    urls = secrets.scan(/^[A-Z]+_DATABASE_URL=(.*)$/).flatten

    assert_equal 4, urls.size
    urls.each do |url|
      assert url.start_with?("postgis://grindin_staging:$POSTGRES_STAGING_PASSWORD@grindin-station-db:5432/"), url
      assert_match %r{/grindin_station_staging(_cache|_queue|_cable)?\z}, url
    end
  end

  # With the real site's two processes three tournaments at once asked for some 41 connections, over the role's limit:
  # publishing, starting and closing answered an error (2026-12-26). With these the same load holds 24.
  test "the test site keeps to the connections its database role may hold; the real site is not held back" do
    clear = config.dig("env", "clear")
    production = YAML.safe_load(ERB.new(Rails.root.join("config/deploy.yml").read).result).dig("env", "clear")

    assert_equal [1, 2, 3], clear.values_at("WEB_CONCURRENCY", "JOB_THREADS", "DB_POOL")
    assert_equal [2, nil, nil], production.values_at("WEB_CONCURRENCY", "JOB_THREADS", "DB_POOL")
    threads = [nil, "2"].map { |value| settings("queue", "JOB_THREADS" => value)["workers"][0]["threads"] }
    pools = [nil, "3"].map { |value| settings("database", "DB_POOL" => value)["primary"]["pool"] }
    assert_equal [[3, 2], [5, 3]], [threads, pools]
  end

  test "staging.sql creates the staging role and its four databases and leaves production alone" do
    sql = Rails.root.join("config/postgres/staging.sql").read

    assert_match(/\\getenv staging_password POSTGRES_STAGING_PASSWORD/, sql)
    assert_match(/CREATE ROLE grindin_staging LOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE .*PASSWORD :'staging_password'/,
                 sql)
    assert_equal 4, sql.scan(/CREATE DATABASE grindin_station_staging\w* OWNER grindin_staging;/).size
    assert_equal 4, sql.scan("CREATE EXTENSION IF NOT EXISTS pgcrypto").size
    assert_equal 1, sql.scan("CREATE EXTENSION IF NOT EXISTS postgis").size
    assert_match(/CREATE ROLE grindin_staging .*CONNECTION LIMIT \d+/, sql,
                 "staging cannot use up Postgres' connections")
    assert_no_match(/grindin_app|grindin_station_production/, sql.gsub(/^--.*$/, ""))
  end

  test "green CI on main deploys the test site, never the real one" do
    flow = workflow("deploy-staging.yml")
    trigger = flow["on"] || flow[true]

    assert_equal ["CI"], trigger.dig("workflow_run", "workflows")
    assert_equal ["main"], trigger.dig("workflow_run", "branches")
    assert_equal "deploy-staging", flow.dig("concurrency", "group"),
                 "a pending staging deploy must never replace a pending production one"
    flow["jobs"].each_value { |job| assert_equal "staging", job["environment"] }
    deploy = flow.dig("jobs", "deploy", "steps").find { |step| step["name"] == "Deploy with Kamal" }
    assert_includes deploy["run"], "bin/kamal deploy -c config/deploy.staging.yml"
  end

  # The rules themselves: test/bin/deploy_gate_test.rb and admin_gate_test.rb.
  test "the real site deploys only from the production branch, after an admin's commit passed the guard" do
    flow = workflow("deploy.yml")
    trigger = flow["on"] || flow[true]

    assert_nil trigger["workflow_run"], "a merge to main must not reach the real site"
    assert_equal ["production"], trigger.dig("push", "branches")
    steps = flow.dig("jobs", "deploy", "steps").map { |step| step["run"].to_s }.join("\n")
    assert_match(%r{^bin/admin-gate\n.*^bin/deploy-gate "\$GITHUB_SHA"$}m, steps)
    assert_operator steps.index("bin/deploy-gate"), :<, steps.index("ssh/known_hosts")
    assert_equal %w[read read], flow["permissions"].values_at("checks", "actions")
    assert_equal "deploy-production", flow.dig("concurrency", "group")
    %w[preflight deploy].each do |name|
      assert_includes flow.dig("jobs", name, "if"), "github.ref == 'refs/heads/production'", name
    end
  end
end
