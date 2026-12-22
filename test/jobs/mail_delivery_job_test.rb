# frozen_string_literal: true

require "test_helper"

class MailDeliveryJobTest < ActiveJob::TestCase
  include ActionMailer::TestHelper

  # A mail server that answers with the given error.
  class Broken
    attr_accessor :settings

    cattr_accessor :error
    def initialize(settings) = @settings = settings
    def deliver!(_mail) = raise(self.class.error)
  end

  def deliver_with(error)
    Broken.error = error
    ActionMailer::Base.add_delivery_method :broken, Broken
    was = ActionMailer::Base.delivery_method
    ActionMailer::Base.delivery_method = :broken
    PasswordsMailer.reset(users(:player_one)).deliver_later
    perform_enqueued_jobs(only: MailDeliveryJob, at: Time.current)
  ensure
    ActionMailer::Base.delivery_method = was
  end

  test "every mailer sends through this job" do
    assert_enqueued_with(job: MailDeliveryJob) { PasswordsMailer.reset(users(:player_one)).deliver_later }
    assert_equal [MailDeliveryJob], ApplicationMailer.descendants.map(&:delivery_job).uniq
  end

  test "a server that is down for a moment is tried again" do
    [Net::OpenTimeout.new, Net::SMTPServerBusy.new("451 try later"), Errno::ECONNREFUSED.new, Errno::ETIMEDOUT.new,
     Net::SMTPAuthenticationError.new("454 4.7.0 Temporary authentication failure")].each do |error|
      assert_nothing_raised { deliver_with(error) }
      assert_enqueued_jobs 1, only: MailDeliveryJob
      clear_enqueued_jobs
    end
  end

  test "a refusal for good is not tried again" do
    assert_raises(Net::SMTPFatalError) { deliver_with(Net::SMTPFatalError.new("550 no such user")) }
    assert_raises(Net::SMTPAuthenticationError) { deliver_with(Net::SMTPAuthenticationError.new("535 bad password")) }
    assert_enqueued_jobs 0, only: MailDeliveryJob
  end
end
