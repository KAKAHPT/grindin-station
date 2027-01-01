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
    load_rows
    @all = params[:all] == "1"
    @summary = @board.summary(@tab)
    @me = viewer_standing
  end

  private

  def load_rows
    table = BOARDS.fetch(@tab)
    @board = board
    @rows = @board.public_send(table)
    @moves = Rankings::Moves.call(@board, table, @rows)
  end

  def board = Rankings::Board.new(board_params, admin: current_user&.admin?)

  # The signed-in player's own line over the list, or their team's (nil when not listed). Found among the loaded rows.
  def viewer_standing
    @board.standing(@rows, @rows.index { |row| helpers.ranking_own?(row) }) if authenticated?
  end

  def board_params
    filters = params.permit(:season, :country, :organizer, :play, :team, :q)
    Features.on?(:teams) ? filters : filters.except(:team)
  end
end
