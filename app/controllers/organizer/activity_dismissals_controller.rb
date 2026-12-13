# frozen_string_literal: true

module Organizer
  # The X on a line of What happened and its Dismiss all (owner, 2026-12-13), like Needs you's: the box is drawn again
  # in place. A line returns when something new happens in it (OrganizerActivity, ActivityDismissal).
  class ActivityDismissalsController < OrganizerController
    public_actions :create, :dismiss_all

    def create
      key = params[:key].to_s
      return head :not_found unless OrganizerActivity.valid_key?(current_user, key)

      ActivityDismissal.dismiss!(current_user, key)
      redraw
    end

    def dismiss_all
      ActivityDismissal.dismiss!(current_user, ActivityDismissal::ALL)
      redraw
    end

    private

    def redraw
      respond_to do |format|
        format.turbo_stream do
          locals = { activity: OrganizerActivity.new(current_user) }
          render turbo_stream: turbo_stream.replace("dashboard_happened", partial: "organizer/dashboard/happened",
                                                                          locals: locals)
        end
        format.html { redirect_to organizer_root_path }
      end
    end
  end
end
