# frozen_string_literal: true

module NoInternet
  # While old rounds are written on the site nobody is told of them one by one: no job is queued (live pages, bell,
  # phone notices, "few places left", rankings). Checked by ApplicationJob and Rankings::RebuildJob.
  module Quiet
    KEY = :no_internet_quiet

    def self.on? = ActiveSupport::IsolatedExecutionState[KEY] == true

    def self.keep
      before = ActiveSupport::IsolatedExecutionState[KEY]
      ActiveSupport::IsolatedExecutionState[KEY] = true
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[KEY] = before
    end
  end
end
