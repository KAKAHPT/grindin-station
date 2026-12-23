# frozen_string_literal: true

# One player's path in a league (/leagues/:league_id/standings/:participant_id): their games with who sat there and
# who won, loaded into the standings' player dialog (frame "player_path"), like a finished tournament's path.
class LeaguePlayersController < ApplicationController
  include PublicEvent

  allow_unauthenticated_access only: :show
  before_action(only: :show) do
    redirect_to league_path(params.expect(:league_id), tab: "standings", locale: params[:locale]) if opened_as_page?
  end

  def show
    @league = ensure_public!(League.find(params.expect(:league_id)))
    ranked = @league.standings_order
    @player = ranked.find { |participant| participant.id == params[:participant_id] }
    return head(:not_found) unless @player

    @place = place_of(ranked)
    @steps = PlayPlayerPath.call(@league, @player)
    render "leagues/standings/player", layout: false
  end

  private

  # A finished league's final place, otherwise the place in the standings now.
  def place_of(ranked)
    @league.finished? && @player.final_position ? @player.final_position : ranked.index(@player) + 1
  end
end
