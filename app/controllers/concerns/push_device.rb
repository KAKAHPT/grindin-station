# frozen_string_literal: true

# The device this browser is, among those a person turned phone notices on for (Push): a signed cookie with the row's
# id. Apart from the session, which ends every 30 days while the notices go on.
module PushDevice
  extend ActiveSupport::Concern

  included { helper_method :push_device }

  private

  def push_device
    return if cookies[:push_device].blank? || current_user.nil?

    @push_device ||= current_user.push_subscriptions.find_by(id: cookies.signed[:push_device])
  end

  def remember_push_device(row)
    cookies.permanent.signed[:push_device] = { value: row.id, httponly: true, same_site: :lax }
  end

  def forget_push_device
    PushSubscription.where(id: cookies.signed[:push_device]).delete_all if cookies[:push_device].present?
    cookies.delete(:push_device)
    @push_device = nil
  end

  # Someone signed in: the same person's notices go on, another person's stop on this phone.
  def settle_push_device
    return if cookies[:push_device].blank?

    @push_device = nil
    push_device ? remember_push_device(push_device) : forget_push_device
  end

  # The person's other devices stop getting notices, as their sessions end.
  def end_other_push_devices(user)
    user.push_subscriptions.where.not(id: cookies.signed[:push_device]).delete_all
  end
end
