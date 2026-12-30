# frozen_string_literal: true

# /rankings (spec M13): ranking points, Elo leaderboard and teams, narrowed by the URL filters. While a module is
# paused (config/features.yml) what belongs to it is left out: the Teams tab and filter without teams, the 1v1
# formats without 1v1.
class RankingsController < ApplicationController
  allow_unauthenticated_access

  # The Elo leaderboard comes first and opens by default (2026-12-10).
  BOARDS = { "elo" => :elo, "points" => :points, "teams" => :teams_board }.freeze
  TABS = BOARDS.keys.freeze
  LIMIT = 20

  def show
    @tab = helpers.ranking_boards.include?(params[:tab]) ? params[:tab] : "elo"
    @board = board
    @rows = @board.public_send(BOARDS.fetch(@tab))
    @all = params[:all] == "1"
    @summary = @board.summary(rated: @tab == "elo")
    load_viewer
  end

  private

  def board = Rankings::Board.new(board_params, admin: current_user&.admin?)

  def load_viewer
    @me = viewer_standing
    @record = @board.record(@me.row) if @me && @tab == "elo"
  end

  # The signed-in player's own line beside the filters (players' tabs only; nil when not listed). Found among the
  # loaded rows by account, so it costs no query.
  def viewer_standing
    return if @tab == "teams" || !authenticated?

    row = @rows.find { |listed| listed.user&.id == current_user.id }
    @board.standing(row.player, @rows) if row
  end

  def board_params
    filters = params.permit(:season, :country, :organizer, :play, :team, :q, :sort)
    Features.on?(:teams) ? filters : filters.except(:team)
  end
end
