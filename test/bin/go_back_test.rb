# frozen_string_literal: true

require "test_helper"
require_relative "../support/throwaway_repo"

# bin/go-back: which version goes back on the site, when it refuses, and that it believes the server, not Kamal's exit
# code. Kamal is a stand-in that keeps the server's state in files.
class GoBackTest < ActiveSupport::TestCase
  include ThrowawayRepo

  KAMAL = <<~SH
    #!/bin/sh
    echo "$*" >> .git/calls
    case "$1 $2" in
      "app version") [ -e .git/unreachable ] && { echo "ERROR (Net::SSH::ConnectionTimeout)"; exit 1; }
                     cat .git/running ;;
      "app containers") cat .git/containers ;;
      "registry login") exit 1 ;;
      rollback*) [ -e .git/rollback ] && . .git/rollback
                 grep -q -- "-web-$2$" .git/containers && echo "$2" > .git/running; exit 0 ;;
    esac
  SH

  setup do
    @one = commit("app/a.rb")
    @two = commit("app/a.rb")
    @three = commit("app/a.rb")
    FileUtils.mkdir_p File.join(@repo, "bin")
    File.write File.join(@repo, "bin/kamal"), KAMAL
    File.chmod 0o755, File.join(@repo, "bin/kamal")
    stand_in "curl", "#!/bin/sh\nprintf 200\n"
    server_has @three, @two, @one
    state "running", @three
  end

  def state(name, text) = File.write(File.join(@repo, ".git", name), "#{text}\n")

  def server_has(*versions)
    lines = versions.map { |version| "0123456789ab   image:#{version}   \"cmd\"   2 days ago   site-web-#{version}" }
    state "containers", ["CONTAINER ID   IMAGE   COMMAND   CREATED   NAMES", *lines].join("\n")
  end

  def running = File.read(File.join(@repo, ".git", "running")).strip

  def go_back(version = "", env: {})
    run_script "bin/go-back", "config/deploy.yml", version, env: { "GS_DOMAIN" => "gs.example.test", **env }
  end

  def assert_refused(reason, *, **)
    output, status = go_back(*, **)
    assert_equal 1, status.exitstatus, output
    assert_includes output, reason
  end

  test "without a version it takes the one before the version running" do
    output, status = go_back
    assert_predicate status, :success?, output
    assert_equal @two, running
    assert_includes File.read(File.join(@repo, ".git", "calls")), "rollback #{@two} -c config/deploy.yml"
  end

  # Kamal keeps the older container of a version started twice under another name, and the version just left is now
  # the newest of the others: going back once more goes further back, never forward.
  test "a second time goes one further back" do
    server_has @two, @three, "#{@two}_replaced_0123456789abcdef", @one
    state "running", @two
    output, status = go_back
    assert_predicate status, :success?, output
    assert_equal @one, running
  end

  test "a version can be asked for by the start of its commit, also a newer one" do
    state "running", @one
    output, status = go_back(@three.first(8))
    assert_predicate status, :success?, output
    assert_equal @three, running
  end

  test "it refuses a version that is not on the server, is running already or is not a commit" do
    server_has @three, @two
    assert_refused "no longer on the server", @one
    assert_refused "already the version running", @three
    assert_refused "7 to 40", "$(reboot)"
    server_has @three
    assert_refused "no version older"
    assert_equal @three, running
  end

  test "it refuses when the database changed in between, unless told it is fine" do
    ["db/migrate/1_x.rb", "db/queue_schema.rb"].each do |file|
      newer = commit(file)
      server_has newer, @three
      state "running", newer
      assert_refused file
      assert_equal newer, running
      _output, status = go_back(env: { "DATABASE_CHANGED_OK" => "true" })
      assert_predicate status, :success?
    end
  end

  test "Kamal ending green without having done it is a failure" do
    state "rollback", "exit 0"
    assert_refused "The site does not run #{@two}"
  end

  test "a site that does not answer afterwards is a failure" do
    stand_in "curl", "#!/bin/sh\nprintf 502\nexit 22\n"
    assert_refused "answers 502"
  end

  test "another machine may try only while nothing was changed" do
    state "unreachable", ""
    assert_equal 75, go_back.last.exitstatus

    FileUtils.rm File.join(@repo, ".git", "unreachable")
    state "rollback", "echo 'Net::SSH::ConnectionTimeout'; exit 1"
    assert_equal 75, go_back.last.exitstatus

    state "rollback", "echo 'Acquiring the deploy lock...'; echo 'Net::SSH::ConnectionTimeout'; exit 1"
    assert_refused "Kamal could not start"

    # Once it is done, not even when the check afterwards cannot reach the server: it would go back twice.
    state "rollback", "echo $2 > .git/running; touch .git/unreachable; exit 0"
    assert_refused "without writing the version"
  end

  test "a lock left by a deploy cut half way is named as the cause" do
    state "rollback", "echo \"Deploy lock found. Run 'kamal lock help' for more information\"; exit 1"
    assert_refused "another deploy is running or was cut half way"
    assert_equal @three, running
  end
end
