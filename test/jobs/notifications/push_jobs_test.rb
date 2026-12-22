# frozen_string_literal: true

require "test_helper"

module Notifications
  # From the bell row to the phone (owner, 2026-12-22).
  class PushJobsTest < ActiveJob::TestCase
    include PushDevices

    setup do
      @user = users(:player_one)
      event = TournamentBuilder.build(players: 0, organizer: event_organizers(:standard_organizer),
                                      state: :registration_open)
      @notice = Notification.create!(user: @user, kind: "waitlist_promoted", subject: event)
      @phone = push_device_of(@user)
    end

    def push(rang_at: Time.current.to_i)
      with_push { PushToDeviceJob.perform_now(@notice.id, @phone.id, rang_at) }
    end

    test "one job for each device, after the live pages' work" do
      push_device_of(@user)
      assert_enqueued_jobs(2, only: PushToDeviceJob) { PushJob.perform_now([@notice.id], Time.current.to_i) }
      assert_equal 10, PushToDeviceJob.new.priority
      assert_equal 2, PushToDeviceJob.concurrency_limit
      @user.push_subscriptions.delete_all
      assert_no_enqueued_jobs(only: PushToDeviceJob) { PushJob.perform_now([@notice.id], Time.current.to_i) }
    end

    test "the message goes sealed, with how long it is worth and what it replaces" do
      sent = nil
      stub_request(:post, @phone.endpoint).with { |request| sent = request }.to_return(status: 201)
      push(rang_at: 1.hour.ago.to_i)
      assert_in_delta 23.hours.to_i, sent.headers["Ttl"].to_i, 5
      assert_equal %w[high aes128gcm], sent.headers.values_at("Urgency", "Content-Encoding")
      assert_match(/\A[\w-]{32}\z/, sent.headers["Topic"])
      assert_match(/\Avapid t=/, sent.headers["Authorization"])
      assert_not_includes sent.body, "registered"
      assert @phone.reload.last_used_at
    end

    test "a busy service is tried again; a refusal is not; a device that is gone is forgotten" do
      stub_request(:post, @phone.endpoint).to_return(status: 503)
      assert_enqueued_jobs(1, only: PushToDeviceJob) { push }
      stub_request(:post, @phone.endpoint).to_timeout
      assert_enqueued_jobs(1, only: PushToDeviceJob) { push }
      stub_request(:post, @phone.endpoint).to_return(status: 403)
      assert_no_enqueued_jobs(only: PushToDeviceJob) { push }
      stub_request(:post, @phone.endpoint).to_return(status: 410)
      push
      assert_not PushSubscription.exists?(@phone.id)
    end

    test "nothing goes once it is too old, or to a phone now someone else's" do
      push(rang_at: 25.hours.ago.to_i)
      @phone.update!(user: users(:player_two))
      push
      assert_not_requested(:post, @phone.endpoint)
    end
  end
end
