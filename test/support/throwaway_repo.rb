# frozen_string_literal: true

require "open3"

# A git repository made for one test, with stand-ins for the commands a script calls, for the tests of the deploy
# scripts (test/bin).
module ThrowawayRepo
  # Nothing of the person's own git set-up (signing, hooks) gets in.
  GIT_ENV = { "GIT_CONFIG_GLOBAL" => File::NULL, "GIT_CONFIG_NOSYSTEM" => "1",
              "GIT_AUTHOR_NAME" => "Test", "GIT_AUTHOR_EMAIL" => "test@example.test",
              "GIT_COMMITTER_NAME" => "Test", "GIT_COMMITTER_EMAIL" => "test@example.test" }.freeze

  def self.included(base)
    base.setup do
      @repo = Dir.mktmpdir
      git "init", "--quiet", "--initial-branch=main"
    end
    base.teardown { FileUtils.rm_rf(@repo) }
  end

  def git(*command)
    output, status = Open3.capture2e(GIT_ENV, "git", *command, chdir: @repo)
    assert_predicate status, :success?, output
    output.strip
  end

  # A new commit on the branch checked out; returns its SHA.
  def commit(*files)
    files.each do |file|
      path = File.join(@repo, file)
      FileUtils.mkdir_p(File.dirname(path))
      File.write(path, SecureRandom.hex)
    end
    git "add", "--all"
    git "commit", "--quiet", "--allow-empty", "--message", "change"
    git "rev-parse", "HEAD"
  end

  # Outside the repository's files: "fake/gh" is found as `gh`, being first in the PATH.
  def stand_in(name, script)
    path = File.join(@repo, ".git", "fake", name)
    FileUtils.mkdir_p(File.dirname(path))
    File.write(path, script)
    File.chmod(0o755, path)
  end

  def run_script(script, *, env: {})
    path = "#{File.join(@repo, '.git', 'fake')}:#{ENV.fetch('PATH')}"
    Open3.capture2e(GIT_ENV.merge("PATH" => path, **env), RbConfig.ruby, Rails.root.join(script).to_s, *,
                    chdir: @repo)
  end
end
