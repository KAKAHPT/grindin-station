# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro/permissions: the module's own switch (as on Admin → Modules) and what the staff may do.
    class PermissionsController < BaseController
      def index
        @permissions = ::Euro::Permissions.all
      end

      def update
        key = ::Euro::Permissions::DEFAULTS.keys.find { |candidate| candidate.to_s == params[:id] }
        raise ActiveRecord::RecordNotFound unless key

        on = params.expect(:on) == "true"
        ::Euro::Permissions.set!(key, on)
        Audit.record("euro_permission_changed", permission: key.to_s, on: on)
        redirect_to admin_euro_permissions_path,
                    notice: t(on ? "admin.euro.permissions.switched_on" : "admin.euro.permissions.switched_off",
                              permission: t("admin.euro.permissions.names.#{key}"))
      end
    end
  end
end
