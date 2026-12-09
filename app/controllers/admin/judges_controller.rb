# frozen_string_literal: true

module Admin
  # /admin/judges (judge profile phase 1, 2026-12-09): the Judge badge requests (Pending by default, Approved,
  # Declined, Revoked) with every answer, Approve, Decline with a reason, and Revoke on approved ones. The search box
  # narrows by the person's name or e-mail. Not behind the judges module: requests can be decided while it is off.
  class JudgesController < BaseController
    FILTERS = %w[pending approved declined revoked].freeze

    before_action :set_filters
    before_action :set_request, only: %i[approve decline revoke]

    def index
      requests = JudgeRequest.public_send(@filter).joins(:user).includes(:user, :decided_by)
      @requests = search(requests).order(created_at: :desc).page(params[:page]).per(50)
      @events_counts = EventStaff.judges.where(user_id: @requests.map(&:user_id)).group(:user_id).count
    end

    def approve
      answer(Judges::Approve.call(@request, by: Current.user), :approved_notice)
    end

    def decline
      reason = params.permit(:reason)[:reason]
      answer(Judges::Decline.call(@request, by: Current.user, reason: reason), :declined_notice)
    end

    def revoke
      answer(Judges::Revoke.call(@request, by: Current.user), :revoked_notice)
    end

    private

    # true → the notice; :not_pending, :reason_needed or :not_approved → that alert.
    def answer(result, notice)
      return back_with(alert: t("admin.judges.#{result}")) unless result == true

      back_with(notice: t("admin.judges.#{notice}", name: @request.user.name))
    end

    # Plain strings only: ?q[]=x is dropped, not a 500; an unknown filter is Pending.
    def set_filters
      filters = params.slice(:filter, :q).permit(:filter, :q)
      @filter = filters[:filter].presence_in(FILTERS) || "pending"
      @q = filters[:q].to_s.strip
    end

    def set_request
      @request = JudgeRequest.includes(:user).find(params.expect(:id))
    end

    def search(scope)
      return scope if @q.empty?

      pattern = "%#{JudgeRequest.sanitize_sql_like(@q)}%"
      users = User.arel_table
      scope.where(users[:name].matches(pattern).or(users[:email_address].matches(pattern)))
    end

    # The list with the filter and search the action was taken from.
    def back_with(message)
      filters = { filter: (@filter unless @filter == "pending"), q: @q.presence }.compact
      redirect_to admin_judges_path(**filters), **message
    end
  end
end
