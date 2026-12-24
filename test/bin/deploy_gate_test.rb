# frozen_string_literal: true

require "test_helper"
require_relative "../support/throwaway_repo"

# bin/deploy-gate: a commit goes to the real site from main, or as an urgent fix within its rules, and never without
# what is already there. GitHub's answers are files here.
class DeployGateTest < ActiveSupport::TestCase # rubocop:disable Metrics/ClassLength
  include ThrowawayRepo

  FIVE = %w[lint scan_ruby scan_js test docker].freeze
  GH = <<~SH
    #!/bin/sh
    case "$2" in
      */workflows/deploy.yml/runs*branch=production*status=success*"actor=o&"*) cat .git/deploys ;;
      */workflows/ci.yml/runs*event=push*) cat .git/ci ;;
      */actions/runs/7/jobs*) cat .git/jobs ;;
      */check-runs*) cat .git/checks ;;
      *) exit 1 ;;
    esac
  SH

  # main: old ── live ── next; the real site has "live".
  setup do
    stand_in "gh", GH
    @old = commit("app/a.rb")
    @live = commit("app/a.rb")
    @next = commit("db/migrate/1_x.rb", "app/a.rb")
    main_is @next
    on_the_site @live
    checks_are FIVE
    ci_is "success"
  end

  def main_is(sha) = git("update-ref", "refs/remotes/origin/main", sha)

  def answer(name, body) = File.write(File.join(@repo, ".git", name), body.to_json)

  def on_the_site(*shas)
    answer "deploys", workflow_runs: shas.map { |sha| { event: "push", head_sha: sha } }
  end

  def green(names) = names.map { |name| { name: name, status: "completed", conclusion: "success" } }
  def checks_are(names) = answer("checks", check_runs: green(names))

  def ci_is(conclusion, jobs: FIVE)
    answer "ci", workflow_runs: [{ id: 7, conclusion: conclusion }]
    answer "jobs", jobs: green(jobs)
  end

  def urgent_from(sha, *files)
    git "checkout", "--quiet", "--detach", sha
    files.map { |file| commit(file) }.last
  end

  def gate(*, before: "", command: "deploy")
    run_script("bin/deploy-gate", *, env: { "GITHUB_REPOSITORY" => "o/r", "PUSHED_FROM" => before,
                                            "KAMAL_COMMAND" => command })
  end

  def assert_goes(*, **)
    output, status = gate(*, **)
    assert_predicate status, :success?, output
  end

  def assert_refused(reason, *, **)
    output, status = gate(*, **)
    assert_not status.success?, output
    assert_includes output, "::error::Not deploying: "
    assert_includes output, reason
  end

  test "a commit of main with five green checks goes, and the same one again" do
    assert_goes @next, before: @live
    assert_goes @live
  end

  test "a commit of main without its five checks is refused" do
    checks_are FIVE - ["test"]
    assert_refused "five checks", @next
  end

  test "without a green deploy to measure from, only a first setup goes, and only from main" do
    on_the_site
    assert_refused "is not known", @next
    assert_goes @next, before: "0" * 40, command: "setup"
    assert_refused "no deploy yet", urgent_from(@live, "app/a.rb"), command: "setup"
  end

  test "an old run started again never takes the site back" do
    assert_refused "Go back", @old
  end

  test "an urgent fix goes when its own push run is green, and again after it is there" do
    fix = urgent_from(@live, "app/a.rb", "test/a_test.rb")
    assert_goes fix, before: @live
    assert_goes "--early", fix
    on_the_site fix, @live
    assert_goes fix
  end

  test "an urgent fix is refused without a green push run of all five jobs" do
    fix = urgent_from(@live, "app/a.rb")
    ci_is "failure"
    assert_refused "CI has not finished green", fix
    ci_is "success", jobs: FIVE - ["docker"]
    assert_refused "five checks", fix
    answer "ci", workflow_runs: []
    assert_refused "CI has not finished green", fix
    assert_goes "--early", fix
  end

  test "an urgent fix never changes the database, the dependencies, the way of deploying or the guard" do
    files = %w[
      db/migrate/2_y.rb db/schema.rb .github/workflows/ci.yml .kamal/secrets config/deploy.yml config/deploy.staging.yml
      bin/deploy-gate bin/production-gate bin/admin-gate Dockerfile bin/docker-entrypoint Gemfile Gemfile.lock
      .ruby-version package.json package-lock.json config/credentials.yml.enc config/features.yml bin/test-part
      bin/kamal .dockerignore config/importmap.rb config/database.yml config/postgres/init.sql vendor/javascript/x.js
    ]
    git "checkout", "--quiet", "--detach", @live
    fix = commit("app/a.rb", "app/db/fine.rb", *files)
    assert_refused "cannot change #{files.sort.join(', ')}: send it by main", fix
    assert_refused "cannot change #{files.sort.join(', ')}: send it by main", "--early", fix
  end

  test "a file moved out of a forbidden folder is seen" do
    live = urgent_from(@live, "db/seeds.rb")
    main_is live
    on_the_site live
    FileUtils.mkdir_p File.join(@repo, "app")
    git "mv", "db/seeds.rb", "app/seeds.rb"
    assert_refused "db/seeds.rb", commit
  end

  test "an urgent branch cut from main instead of production is refused" do
    assert_refused "cut the urgent branch from origin/production", urgent_from(@next, "app/a.rb")
    assert_refused "cut the urgent branch from origin/production", "--early", urgent_from(@next, "app/a.rb")
  end

  # The deploy of a release failed half way: production is ahead of the site.
  test "an urgent branch cut from a release that did not go out is told which version is on the site" do
    fix = urgent_from(@next, "app/a.rb")
    assert_refused "last green deploy: #{@live}", fix, before: @next
    assert_refused "The last release did not go out", fix, before: @next
  end

  # Anyone who can write to the repository can push a tag.
  test "a tag called origin/main does not make a commit one of main" do
    fix = urgent_from(@live, "db/migrate/2_y.rb")
    git "tag", "origin/main", fix
    assert_refused "db/migrate/2_y.rb", fix
  end

  test "a commit inside a pull request merged into main was never main: it goes only by the urgent rules" do
    inner = urgent_from(@live, "db/migrate/2_y.rb")
    good = urgent_from(@live, "app/b.rb")
    git "checkout", "--quiet", "--detach", @next
    [inner, good].each { |side| git "merge", "--quiet", "--no-ff", "--message", "merge", side }
    main_is git("rev-parse", "HEAD")
    assert_refused "db/migrate/2_y.rb", inner
    # An urgent fix that reached main before the real site still goes.
    assert_goes good
    assert_goes git("rev-parse", "HEAD")
  end

  test "an urgent fix is five commits at most, without merges" do
    assert_goes urgent_from(@live, *Array.new(5) { "app/a.rb" })
    assert_refused "at most 5", urgent_from(@live, *Array.new(6) { "app/a.rb" })

    side = urgent_from(@live, "app/b.rb")
    urgent_from(@live, "app/c.rb")
    git "merge", "--quiet", "--no-ff", "--message", "merge", side
    assert_refused "merge commits", git("rev-parse", "HEAD")
  end

  # A refused push leaves the branch ahead of the site: the next one is measured from the site, not from the branch.
  test "what was refused once does not slip in under a second push" do
    refused = urgent_from(@live, "db/migrate/2_y.rb")
    assert_refused "db/migrate/2_y.rb", urgent_from(refused, "app/a.rb"), before: refused
  end

  test "main goes again only once it has the urgent fix, brought by a merge commit" do
    fix = urgent_from(@live, "app/a.rb")
    on_the_site fix, @live
    assert_refused "not on main yet", @next, before: fix

    git "checkout", "--quiet", "--detach", @next
    git "merge", "--quiet", "--no-ff", "--strategy-option=ours", "--message", "merge", fix
    main_is git("rev-parse", "HEAD")
    assert_goes git("rev-parse", "HEAD"), before: fix
  end

  test "a second urgent fix stands on the first" do
    first = urgent_from(@live, "app/a.rb")
    on_the_site first, @live
    assert_goes urgent_from(first, "app/b.rb"), before: first
    assert_refused "not on main yet", urgent_from(@live, "app/b.rb"), before: first
  end

  # The commit before may be on the site though its deploy did not finish green.
  test "a push by force that drops a commit is refused" do
    assert_refused "by force", @live, before: @next
    assert_refused "by force", @live, before: "a" * 40
  end

  test "a run of a pull request from a branch called production does not say what is on the site" do
    answer "deploys", workflow_runs: [{ event: "pull_request", head_sha: "b" * 40 }, { event: "push", head_sha: @live }]
    assert_goes @next
  end

  test "when GitHub does not answer nothing goes" do
    FileUtils.rm File.join(@repo, ".git", "deploys")
    assert_refused "GitHub did not answer", @next
  end
end
