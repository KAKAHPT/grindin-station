# frozen_string_literal: true

module NoInternet
  # Checks or writes what a computer sent (Update). Lost half way, nothing of it is on the site and the page that
  # follows it queues it again (Update#revive).
  class UpdateJob < ApplicationJob
    def perform(update)
      update.work
    rescue StandardError => e
      Rails.error.report(e, handled: true, context: { job: self.class.name })
    end
  end
end
