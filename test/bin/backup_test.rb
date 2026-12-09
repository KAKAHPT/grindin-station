# frozen_string_literal: true

require "test_helper"
require "open3"
require "tmpdir"

class BackupScriptTest < ActiveSupport::TestCase
  SCRIPT = Rails.root.join("bin/backup").to_s

  def run_backup(dir, keep: nil, storage: nil, keep_storage: nil)
    env = { "BACKUP_DIR" => dir, "STORAGE_DIR" => storage || File.join(dir, "no-storage-here") }
    env["KEEP"] = keep.to_s if keep
    env["KEEP_STORAGE"] = keep_storage.to_s if keep_storage
    Open3.capture2e(env, SCRIPT, "--dry-run")
  end

  def seed_dumps(dir, count)
    Array.new(count) do |i|
      stamp = Time.utc(2026, 10, 1) + i.days
      path = File.join(dir, "#{stamp.strftime('%Y%m%dT%H%M%SZ')}.dump")
      File.write(path, "fake")
      path
    end
  end

  test "dry run keeps the 14 newest dumps and removes the rest" do
    Dir.mktmpdir do |dir|
      dumps = seed_dumps(dir, 20)
      File.write(File.join(dir, "notes.txt"), "not a dump")

      output, status = run_backup(dir)

      assert status.success?, output
      remaining = Dir.glob(File.join(dir, "*.dump"))
      assert_equal dumps.last(14), remaining
      assert_path_exists File.join(dir, "notes.txt")
      assert_match(/dry run/i, output)
    end
  end

  test "rotation is idempotent and honours KEEP" do
    Dir.mktmpdir do |dir|
      dumps = seed_dumps(dir, 5)

      2.times do
        output, status = run_backup(dir, keep: 3)
        assert status.success?, output
      end

      assert_equal dumps.last(3), Dir.glob(File.join(dir, "*.dump"))
    end
  end

  test "dry run never calls docker or rclone" do
    Dir.mktmpdir do |dir|
      output, status = run_backup(dir)
      assert status.success?, output
      assert_empty Dir.glob(File.join(dir, "*.dump"))
    end
  end

  # Owner, 2026-12-09: the server's backups hold the uploaded images too, not only the database.
  test "the uploaded images are archived beside the dumps, owner-only" do
    Dir.mktmpdir do |dir|
      storage = File.join(dir, "volume")
      FileUtils.mkdir_p(File.join(storage, "ab/cd"))
      File.write(File.join(storage, "ab/cd/abcd123"), "picture bytes")

      output, status = run_backup(File.join(dir, "backups"), storage: storage)

      assert status.success?, output
      archives = Dir.glob(File.join(dir, "backups", "*.storage.tar.gz"))
      assert_equal 1, archives.size, output
      assert_equal "600", format("%o", File.stat(archives.first).mode & 0o777)
      listing, = Open3.capture2("tar", "-tzf", archives.first)
      assert_includes listing.lines.map(&:strip), "./ab/cd/abcd123"
      assert_empty Dir.glob(File.join(dir, "backups", "*.partial"))
    end
  end

  test "image archives keep the KEEP_STORAGE newest, dumps keep their own KEEP" do
    Dir.mktmpdir do |dir|
      dumps = seed_dumps(dir, 4)
      archives =
        Array.new(5) do |i|
          path = File.join(dir, "#{(Time.utc(2026, 10, 1) + i.days).strftime('%Y%m%dT%H%M%SZ')}.storage.tar.gz")
          File.write(path, "fake")
          path
        end

      output, status = run_backup(dir, keep: 3, keep_storage: 2)

      assert status.success?, output
      assert_equal dumps.last(3), Dir.glob(File.join(dir, "*.dump"))
      assert_equal archives.last(2), Dir.glob(File.join(dir, "*.storage.tar.gz"))
    end
  end

  test "without an images folder the backup says so and goes on" do
    Dir.mktmpdir do |dir|
      output, status = run_backup(dir)

      assert status.success?, output
      assert_match(/no images folder/i, output)
      assert_empty Dir.glob(File.join(dir, "*.storage.tar.gz"))
    end
  end

  test "a new backup directory is readable by its owner only" do
    Dir.mktmpdir do |parent|
      dir = File.join(parent, "backups")

      output, status = run_backup(dir)

      assert status.success?, output
      assert_equal "700", format("%o", File.stat(dir).mode & 0o777)
    end
  end
end
