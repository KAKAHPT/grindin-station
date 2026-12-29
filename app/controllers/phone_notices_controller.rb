# frozen_string_literal: true

# Turning phone notices on for this device and off for any of one's own (the account's card, Push).
class PhoneNoticesController < ApplicationController
  rate_limit to: 20, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to account_path(section: "phone"), alert: t("flash.alert.try_again_later") }

  def create
    turn_on
    back(bell_notice: t("phone_notices.turned_on"))
  rescue ActiveRecord::RecordInvalid
    # A browser with a push service Push::HOSTS does not know shows up here, by its host only.
    Rails.logger.warn("Push: device refused (#{subscription[:endpoint].to_s[%r{\Ahttps://([^/]+)}, 1]})")
    back(alert: t("phone_notices.refused"))
  end

  def destroy
    row = current_user.push_subscriptions.find(params.expect(:id))
    row == push_device ? forget_push_device : row.delete
    back(bell_notice: t("phone_notices.turned_off"))
  end

  private

  def turn_on
    row = PushSubscription.register(user: current_user, user_agent: request.user_agent, locale: I18n.locale.to_s,
                                    **subscription)
    # The browser changed its address: the old one is of no use.
    push_device&.delete unless push_device == row
    remember_push_device(row)
  end

  def subscription
    params.expect(push_subscription: %i[endpoint p256dh auth]).to_h.symbolize_keys
  end

  def back(**) = redirect_to(account_path(locale: params[:locale], section: "phone"), **)
end
