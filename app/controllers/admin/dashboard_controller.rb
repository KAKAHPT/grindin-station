# frozen_string_literal: true

module Admin
  class DashboardController < BaseController
    def show
      @overview = Overview.call
      @waiting = Waiting.new(user: Current.user)
    end
  end
end
