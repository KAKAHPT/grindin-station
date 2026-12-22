# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"

# bin/restore with a stand-in for docker that writes down each command and what it was given to read.
class RestoreScriptTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("bin/restore").to_s
  DOCKER = <<~SH
    #!/usr/bin/env bash
    n=$(ls "$LOG_DIR" | wc -l | tr -d ' ')
    echo "$*" > "$LOG_DIR/$n"
    cat >> "$LOG_DIR/$n"
    if [[ "$*" == *pg_restore* ]]; then echo "CREATE TABLE public.events ();"; exit "${PG_RESTORE_EXIT:-0}"; fi
  SH

  def restore(pg_restore_exit: 0) # rubocop:disable Metrics/AbcSize -- one stand-in, one run
    Dir.mktmpdir do |dir|
      File.write(File.join(dir, "docker"), DOCKER, perm: 0o755)
      File.write(File.join(dir, "a.dump"), "dump")
      log = File.join(dir, "log").tap { |path| Dir.mkdir(path) }
      env = { "PATH" => "#{dir}:#{ENV.fetch('PATH')}", "LOG_DIR" => log, "DB_NAME" => "scratch",
              "PG_RESTORE_EXIT" => pg_restore_exit.to_s }
      output, status = Open3.capture2e(env, SCRIPT, File.join(dir, "a.dump"), stdin_data: "scratch\n")
      calls = Dir.children(log).sort_by(&:to_i).map { |name| File.read(File.join(log, name)) }
      yield calls, status, output
    end
  end

  test "everything in the database goes before the dump comes in, in one transaction" do
    restore do |calls, status, output|
      assert status.success?, output
      assert_equal 3, calls.size
      command, *sql = calls.second.lines.map(&:chomp)

      assert_match(/psql .*ON_ERROR_STOP=1/, command)
      # A stream cut half way never reaches COMMIT, so nothing of it stays.
      assert_no_match(/single-transaction/, command)
      assert_equal ["BEGIN;", "DROP SCHEMA public CASCADE;", "COMMIT;"], [*sql.first(2), sql.last]
      assert_operator sql.index("CREATE SCHEMA public AUTHORIZATION pg_database_owner;"), :<,
                      sql.index("CREATE TABLE public.events ();")
      assert_match(/OWNER TO grindin_app/, calls.last)
    end
  end

  test "a dump that cannot be read to its end touches nothing" do
    restore(pg_restore_exit: 1) do |calls, status, _output|
      assert_not status.success?
      assert_equal 1, calls.size
      assert_match(/pg_restore/, calls.first)
    end
  end
end
