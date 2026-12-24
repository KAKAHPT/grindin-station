# frozen_string_literal: true

module NoInternet
  # Nightly: the logs computers sent, and the versions of the site saved beside them, 30 days after their last change.
  class TrimJob < ApplicationJob
    def perform = Rails.logger.info("NoInternet::TrimJob deleted updates=#{Update.purge}")
  end
end
