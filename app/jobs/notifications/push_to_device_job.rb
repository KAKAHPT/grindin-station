# frozen_string_literal: true

module Notifications
  # One notice to one device. After everything the live pages need (priority), and two at a time at most, so a slow
  # push service never holds all the workers. Only ids and a time in its arguments: no address or text in the queue.
  class PushToDeviceJob < ApplicationJob
    queue_as :default
    queue_with_priority 10
    limits_concurrency to: 2, key: ->(*) { "push" }, duration: 1.minute

    retry_on(Push::Unavailable, attempts: 4, wait: :polynomially_longer) { |_job, error| Rails.logger.warn("Push: #{error.message}") }
    discard_on(Push::Refused) { |_job, error| Rails.error.report(error, handled: true) }

    def perform(notification_id, device_id, rang_at)
      notification = Notification.find_by(id: notification_id)
      device = PushSubscription.find_by(id: device_id)
      # The phone may have changed hands, or the notice be too old to matter, while this waited.
      return if notification.nil? || device.nil? || device.user_id != notification.user_id

      left = Push::KINDS.fetch(notification.kind).to_i - (Time.current.to_i - rang_at)
      send_to(device, notification, left) if left.positive?
    end

    private

    def send_to(device, notification, seconds)
      notice = Push::Notice.for(notification, device.locale) or return

      topic = Push.encode(Digest::SHA256.digest(notice[:tag])).first(32)
      Push::Client.deliver(device, notice.to_json, ttl: seconds, topic: topic)
      device.update_columns(last_used_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    rescue Push::Gone
      device.delete
    end
  end
end
