# frozen_string_literal: true

# A verified judge applies to judge an event from its page, or takes the application back.
class JudgeApplicationsController < ApplicationController
  include PublicEvent

  rate_limit to: 10, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_back_or_to(events_path, alert: t("flash.alert.try_again_later")) }

  before_action :load_event

  def create
    message = params.fetch(:judge_application, {}).permit(:message)[:message]
    JudgeApplications::Apply.call(event: @event, user: current_user, message: message)
    redirect_to event_path, bell_notice: t("judge_applications.sent", event: @event.name)
  rescue JudgeApplications::Refused => e
    redirect_to event_path, alert: t("judge_applications.refused.#{e.message}")
  end

  def destroy
    JudgeApplications::Withdraw.call(event: @event, user: current_user)
    redirect_to event_path, bell_notice: t("judge_applications.withdrawn", event: @event.name)
  rescue JudgeApplications::Refused => e
    redirect_to event_path, alert: t("judge_applications.refused.#{e.message}")
  end

  private

  def load_event = @event = ensure_public!(Event.find(params.expect(:event_id)))

  def event_path
    locale = params[:locale]
    @event.is_a?(League) ? league_path(@event.slug, locale: locale) : play_event_path(@event.slug, locale: locale)
  end
end
