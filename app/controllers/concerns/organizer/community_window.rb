# frozen_string_literal: true

module Organizer
  # The two windows of Community (invite, write): asked for with the chosen players, they say who gets it and send from
  # there. Whatever is refused is said in the window, which stays with what it held.
  module CommunityWindow
    extend ActiveSupport::Concern

    included do
      require_organizer
      layout :modal_layout
      rescue_from Community::Refused, with: :refuse
      rate_limit to: 120, within: 10.minutes, by: -> { current_user.id },
                 with: -> { refuse(Community::Refused.new(:too_often)) }
    end

    private

    # The ids come in one field, with spaces between them: 500 of them are too many for as many fields.
    def player_ids = @player_ids ||= params[:players].to_s.split.uniq

    # Chosen with the boxes, not from one player's menu: the boxes are emptied once it is sent.
    def chosen? = @chosen ||= params[:chosen].present?

    # The window empties itself; the page asks for itself again (community_controller.js) and shows the notice.
    def sent(notice)
      flash[:notice] = notice
      respond_to do |format|
        format.turbo_stream { render turbo_stream: turbo_stream.update("modal", "") }
        format.html { redirect_to organizer_community_path }
      end
    end

    def refuse(refused)
      chosen?
      @refused = refused
      render :window, formats: :html, status: :unprocessable_content
    end
  end
end
