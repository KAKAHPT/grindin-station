# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro: the Final, what the staff may do, who holds the roles, and the module's latest activity.
    class OverviewController < BaseController
      def show
        @permissions = ::Euro::Permissions.all
        @role_counts = ::Euro::Role.active.group(:role).count
        @final_tos = ::Euro::Role.active.final_tos.includes(:user)
        @activity = AuditEvent.where("action LIKE 'euro\\_%'").recent.includes(:actor_user).limit(10)
      end
    end
  end
end
