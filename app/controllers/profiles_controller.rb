# frozen_string_literal: true

# A player's public profile (/p/:handle). Hidden profiles answer 404, so their existence is not revealed.
class ProfilesController < ApplicationController
  allow_unauthenticated_access
  layout "public"

  def show
    @user = User.find_by(handle: params.expect(:handle))
    raise ActiveRecord::RecordNotFound unless @user&.profile_visible_to?(current_user)

    choose_view
    @team = @user.team_membership&.team if Features.on?(:teams) && @user.team.present?
    @view == :judge ? load_judge_record : load_history
    @thin_page = thin_page?
  end

  private

  # "Results on my profile" switched off (User#show_results): visitors get the profile without results or events.
  # Tournaments and leagues are counted apart (2026-12-10): the page opens on the tournaments (on the
  # leagues when there are none) and a Tournaments · Leagues switch shows when the player has both.
  def load_history
    @results_hidden = !@user.show_results? && current_user != @user
    @history = @results_hidden ? [] : Profiles::History.call(user: @user)
    choose_kind
    @summary = Profiles::Summary.call(@shown)
    @commander_arts = CommanderArt.for(@history.filter_map(&:commander))
    peak = peak_elo
    @feats = @kinds.index_with { |kind| Profiles::Feats.call(@history.select { |row| row.kind == kind }, peak_elo: peak) }
  end

  # The all-time cEDH pods rating's peak, once the player is no longer provisional (Rankings), for the feats.
  def peak_elo
    return unless Features.on?(:rankings) && @user.player

    rating = EloRating.find_by(player: @user.player, season: nil, play: "multiplayer")
    rating.peak if rating && rating.games >= Rankings::Elo::PROVISIONAL_GAMES
  end

  def choose_kind
    @kinds = @history.map(&:kind).uniq
    @kind = @kinds == ["league"] ? "league" : "tournament"
    @shown = @history.select { |row| row.kind == @kind }
  end

  # The Player | Judge switch (judge profile, 2026-12-09): a judge who made the view public shows it to whoever may
  # see the profile; the judge always sees their own. "Results on my profile" does not hide it.
  # The address alone opens the view the judge chose; ?view=player or ?view=judge asks for one.
  def choose_view
    @judge_view_visible = Features.on?(:judges) && @user.judge? && (@user.judge_public? || current_user == @user)
    @view = @judge_view_visible && judge_view_asked? ? :judge : :player
  end

  def judge_view_asked?
    params[:view] == "judge" || (params[:view] != "player" && @user.judge_view_first?)
  end

  # Nothing here for a search engine to list. The judge view counts only when it is the page's own address; its events
  # are the judge's, or else the player's, one press away.
  def thin_page?
    return @history.blank? if @view == :player
    return true unless @user.judge_view_first?

    @record.events_count.zero? && !(@user.show_results? && Profiles::History.call(user: @user).any?)
  end

  def load_judge_record
    @year = Integer(params[:year], exception: false)
    @record = Judges::Record.call(@user, year: @year)
  end
end
