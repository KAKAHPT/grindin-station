# frozen_string_literal: true

# /account/judge (judge profile phase 1, 2026-12-09): someone asks for the Judge badge. A site admin decides on
# /admin/judges; the account's Judge card shows where the request stands. One pending request at a time, and a new
# one 30 days after a decline (JudgeRequest#may_ask).
class JudgeRequestsController < ApplicationController
  FIELDS = %i[kind programme level credential experience reference country languages accepted_conduct].freeze

  rate_limit to: 5, within: 10.minutes, only: :create, by: -> { current_user.id },
             with: -> { redirect_to account_path(anchor: "judge"), alert: t("flash.alert.try_again_later") }

  def new
    @judge_request = JudgeRequest.new(kind: "certified", country: current_user.country,
                                      languages: current_user.judge_languages)
  end

  def create
    @judge_request = JudgeRequest.new(params.expect(judge_request: FIELDS).merge(user: current_user))
    return render(:new, status: :unprocessable_content) unless @judge_request.save

    Audit.record("judge_requested", subject: @judge_request)
    redirect_to account_path(anchor: "judge"), bell_notice: t("flash.bell.judge_requested")
  rescue ActiveRecord::RecordNotUnique # a second submit at the same moment: the first request is already pending
    redirect_to account_path(anchor: "judge"), alert: t("flash.alert.judge_request_pending")
  end
end
