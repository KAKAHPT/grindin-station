# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro/activity: the module's audit rows, newest first, fifty a page, by type and by the person's name.
    class ActivityController < BaseController
      PER_PAGE = 50
      KINDS = AuditEvent::ACTIONS.grep(/\Aeuro_/).freeze

      def index
        @kind = params[:kind].to_s.presence_in(KINDS)
        @query = params[:q].to_s.squish.first(80)
        @rows = rows.page(params[:page].to_i.clamp(1, 10_000)).per(PER_PAGE)
      end

      private

      def rows
        scope = AuditEvent.where(action: @kind || KINDS).recent.includes(:actor_user)
        return scope if @query.blank?

        scope.joins(:actor_user).where("users.name ILIKE ?", "%#{AuditEvent.sanitize_sql_like(@query)}%")
      end
    end
  end
end
