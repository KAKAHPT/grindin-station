# frozen_string_literal: true

module Play
  # Public standings of one event (/t/:slug/standings), in the play layout.
  class StandingsController < BaseController
    public_actions :show, :player
    before_action(only: :player) { redirect_to action: :show, locale: params[:locale] if opened_as_page? }

    def show
      @tournament = current_event
      @standings = EventParticipant.standings_for(current_event, avatars: true)
      @standings_in_modal = false
      render "event_participants/index"
    end

    # One player's path through the event, loaded into the standings' dialog (frame "player_path"): from the first
    # round on, with their place (final, or their row in the standings while the event runs).
    def player
      return head(:not_found) unless started?

      standings = EventParticipant.standings_for(current_event)
      @player = standings.find { |p| p.id == params[:participant_id] }
      return head(:not_found) unless @player&.ranked?

      @place = place_of(@player, standings)
      @steps = PlayPlayerPath.call(current_event, @player)
      render layout: false
    end

    private

    # From the first round on: Swiss or the cut running, or the event over.
    def started? = current_event.swiss? || current_event.single_elimination? || current_event.finished?

    # The final position once the event is over, else the player's row in the standings' order; none while the event
    # hides its standings.
    def place_of(player, standings)
      return if current_event.standings_hidden?
      return player.final_position if current_event.finished? && player.final_position

      Feeds::Standings.ranked(current_event, standings).index { |row| row.id == player.id }&.+(1)
    end
  end
end
