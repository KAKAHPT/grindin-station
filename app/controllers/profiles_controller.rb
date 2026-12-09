# frozen_string_literal: true

# A player's public profile (/p/:handle). Hidden profiles answer 404, so their existence is not revealed.
class ProfilesController < ApplicationController
  allow_unauthenticated_access
  layout "public"

  def show
    @user = User.find_by(handle: params.expect(:handle))
    raise ActiveRecord::RecordNotFound unless @user&.profile_visible_to?(current_user)

    choose_view
    @view == :judge ? load_judge_record : load_history
  end

  private

  # "Results on my profile" switched off (User#show_results): visitors get the profile without results or events.
  def load_history
    @results_hidden = !@user.show_results? && current_user != @user
    @history = @results_hidden ? [] : Profiles::History.call(user: @user)
    @summary = Profiles::Summary.call(@history)
    @commander_arts = CommanderArt.for(@history.filter_map(&:commander))
  end

  # The Player | Judge switch (judge profile, 2026-12-09): a judge who made the view public shows it to whoever may
  # see the profile; the judge always sees their own. "Results on my profile" does not hide it.
  def choose_view
    @judge_view_visible = Features.on?(:judges) && @user.judge? && (@user.judge_public? || current_user == @user)
    @view = @judge_view_visible && params[:view] == "judge" ? :judge : :player
  end

  def load_judge_record
    @year = Integer(params[:year], exception: false)
    @record = Judges::Record.call(@user, year: @year)
  end
end
