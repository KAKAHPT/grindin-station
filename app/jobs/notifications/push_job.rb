# frozen_string_literal: true

module Notifications
  # Bell notices just written (Push.later): one job for each device of the people who got them.
  class PushJob < ApplicationJob
    queue_as :default

    def perform(notification_ids, rang_at)
      pairs = Notification.where(id: notification_ids)
        .joins("JOIN push_subscriptions ON push_subscriptions.user_id = notifications.user_id")
        .pluck("notifications.id", "push_subscriptions.id")
      ActiveJob.perform_all_later(pairs.map { |notice, device| PushToDeviceJob.new(notice, device, rang_at) })
    end
  end
end
