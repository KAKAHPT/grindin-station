# frozen_string_literal: true

module JudgeApplications
  # The judge takes back an application that has no answer yet.
  class Withdraw
    def self.call(event:, user:)
      application = event.judge_applications.find_by(user: user) || JudgeApplications.refuse!("answered")
      application.with_lock do
        JudgeApplications.refuse!("answered") unless application.pending?
        application.update!(state: "withdrawn")
      end
      Audit.record(:judge_application_withdrawn, actor: user, subject: application, event: event)
      application
    end
  end
end
