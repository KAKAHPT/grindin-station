# frozen_string_literal: true

require "test_helper"
require "open3"
require "yaml"

# bin/test-part shares CI's tests out between machines: a file left out would never run again and nobody would see it.
class TestPartTest < ActiveSupport::TestCase
  CI = YAML.safe_load(Rails.root.join(".github/workflows/ci.yml").read)["jobs"]
  PARTS = CI.dig("test_part", "strategy", "matrix", "part")

  def part(name) = Open3.capture2e(RbConfig.ruby, Rails.root.join("bin/test-part").to_s, name)

  def files(number, parts = PARTS.size)
    output, status = part("#{number}/#{parts}")
    assert_predicate status, :success?, output
    output.split("\n")
  end

  # What `bin/rails test` and `bin/rails test:system` load, asked of Rails itself.
  def rails_files
    Dir.chdir(Rails.root) do
      Rails::TestUnit::Runner.send(:list_tests, []).to_a +
        Rails::TestUnit::Runner.send(:list_tests, ["test/system/**/*_test.rb"]).to_a
    end
  end

  test "the parts of ci.yml together are every test file, none twice" do
    assert_equal (1..PARTS.size).to_a, PARTS
    assert_equal rails_files.sort, PARTS.flat_map { |number| files(number) }.sort
  end

  test "a part holds system tests or the others, never both, and none is empty" do
    PARTS.each do |number|
      assert_equal 1, files(number).map { |file| file.start_with?("test/system/") }.uniq.size, "part #{number}"
    end
  end

  test "a part that does not exist is refused" do
    ["0/5", "6/5", "1/1", "", "x"].each { |name| assert_not part(name).last.success?, name }
  end

  test "ci.yml runs every part, with the simulation in the first, and one job named test waits for all" do
    job = CI["test_part"]
    assert_equal false, job.dig("strategy", "fail-fast")
    run = job["steps"].find { |step| step["name"] == "Run tests" }["run"]
    assert_includes run, "files=$(bin/test-part ${{ matrix.part }}/${{ strategy.job-total }})\n"
    assert_includes run, "bin/rails db:test:prepare test:prepare"
    simulation = job["steps"].find { |step| step["run"] == 'bin/rails "grindin:simulate[2000]"' }
    assert_equal "matrix.part == 1", simulation["if"]
    assert(job["steps"].none? { |step| step["continue-on-error"] })

    # GitHub counts a skipped required check as passed: it must always run, and fail on anything but success.
    final = CI["test"]
    assert_equal "test_part", final["needs"]
    assert_equal "always()", final["if"]
    assert_equal ['test "${{ needs.test_part.result }}" = success'], final["steps"].pluck("run")
  end
end
