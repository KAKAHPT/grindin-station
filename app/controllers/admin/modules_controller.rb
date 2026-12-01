# frozen_string_literal: true

module Admin
  # /admin/modules: turn each pausable module on or off on this site (Features). The file config/features.yml is the
  # default; the switch wins over it at once, no deploy. Tournaments are not a module and have no switch.
  class ModulesController < BaseController
    def index
      @modules = Features::NAMES.map { |name| [name, Features.on?(name), Features.default?(name)] }
    end

    def update
      name = Features::NAMES.find { |candidate| candidate.to_s == params[:id] }
      raise ActiveRecord::RecordNotFound unless name

      on = params.expect(:on) == "true"
      Features.switch!(name, on)
      Audit.record("module_switched", module: name.to_s, on: on)
      redirect_to admin_modules_path,
                  notice: t(on ? "admin.modules.switched_on" : "admin.modules.switched_off",
                            module: t("admin.modules.names.#{name}"))
    end
  end
end
