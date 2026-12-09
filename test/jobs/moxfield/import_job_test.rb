# frozen_string_literal: true

require "test_helper"

module Moxfield
  class ImportJobTest < ActiveJob::TestCase
    URL = "https://api2.moxfield.com/v3/decks/all/jrEYWVwmNkmcu1ykoAIHBg"

    setup { @deck = decks(:four_c_p).tap { |deck| deck.update!(state: "importing") } }

    def run_job = with_env("MOXFIELD_USER_AGENT" => "MoxKey; test") { ImportJob.perform_now(@deck) }

    test "import job is limited to one at a time and waits the interval" do
      assert_equal 1, ImportJob.concurrency_limit
      assert_equal "moxfield", ImportJob.new(@deck).concurrency_key.to_s.split("/").last
      stub_request(:get, URL).to_return(status: 200, body: file_fixture("moxfield/deck.json").read)
      waits = []
      Throttle.sleeper = ->(seconds) { waits << seconds }
      SiteSetting.set(Throttle::KEY, Throttle.now + 5) # a call "just went out": the job must wait for it
      run_job
      assert_equal 1, waits.size
      assert_in_delta 5, waits.first, 0.5
      assert @deck.reload.ready?
    ensure
      Throttle.sleeper = ->(seconds) { sleep(seconds) }
    end

    test "throttle spaces two calls by the interval" do
      starts = []
      2.times { Throttle.call(interval: 0.2) { starts << Process.clock_gettime(Process::CLOCK_MONOTONIC) } }
      assert_operator starts.last - starts.first, :>=, 0.19
    end

    test "import job marks unreadable decks failed without retrying" do
      stub_request(:get, URL).to_return(status: 404, body: "{}")
      assert_no_enqueued_jobs(only: ImportJob) { run_job }
      assert_equal %w[failed unreadable], @deck.reload.slice(:state, :failure).values
    end

    test "without a user agent nothing is sent" do
      ImportJob.perform_now(@deck)
      assert_not_requested :get, URL
      assert_equal %w[failed unavailable], @deck.reload.slice(:state, :failure).values
    end

    test "an unavailable Moxfield is tried again later" do
      stub_request(:get, URL).to_return(status: 503, body: "")
      assert_enqueued_with(job: ImportJob) { run_job }
      assert_equal "importing", @deck.reload.state
    end
  end
end
