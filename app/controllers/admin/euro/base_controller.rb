# frozen_string_literal: true

module Admin
  module Euro
    # Admin Euro (/admin/euro): the championship's pages for site admins only. Inside this namespace the module's
    # own classes are written ::Euro::… (Euro alone is Admin::Euro here).
    class BaseController < Admin::BaseController
      helper_method :championship

      private

      def championship = @championship ||= ::Euro::Championship.current
    end
  end
end
