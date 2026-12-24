# frozen_string_literal: true

require "test_helper"
require_relative "../support/throwaway_repo"

# bin/admin-gate: whoever can write to the repository can press Run workflow; only an admin reaches the real site.
class AdminGateTest < ActiveSupport::TestCase
  include ThrowawayRepo

  def passes?(answer)
    stand_in "gh", "#!/bin/sh\n[ \"$2\" = repos/o/r/collaborators/someone/permission ] || exit 1\n#{answer}\n"
    env = { "PATH" => "#{@repo}/.git/fake:#{ENV.fetch('PATH')}", "GITHUB_REPOSITORY" => "o/r",
            "GITHUB_TRIGGERING_ACTOR" => "someone" }
    Open3.capture2e(env, "bash", "-e", Rails.root.join("bin/admin-gate").to_s).last.success?
  end

  test "an admin passes; a collaborator, a stranger and no answer do not" do
    assert passes?("echo admin")
    assert_not passes?("echo write")
    assert_not passes?("echo read")
    assert_not passes?("exit 1")
  end
end
