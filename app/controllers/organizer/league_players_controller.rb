# frozen_string_literal: true

module Organizer
  # A league player's sheet, opened from the Players tab (owner on a phone, 2026-12-21): their place, points, record,
  # win rate and games, and what the staff can do about them: suspend from tables (organizer, judge), mark paid
  # (organizer, judge, scorekeeper), remove or readmit (organizer, judge; LeaguesController's own actions).
  class LeaguePlayersController < OrganizerController
    allow_roles :organizer, :judge, :scorekeeper, only: :show
    allow_roles :organizer, :judge, only: %i[suspend lift]

    PRESET_DAYS = %w[1 3 7].freeze

    def show
      @league = staffed_event
      @player = @league.event_participants.includes(player: :user).find(params.expect(:id))
      ranked = @league.standings_order
      @ranked = ranked.find { |participant| participant.id == @player.id }
      @place = ranked.index(@ranked)&.+(1)
      @steps = PlayPlayerPath.call(@league, @player)
      render layout: modal_layout
    end

    def suspend
      league, participant = league_and_player
      form = params.permit(:days, :until, :reason)
      Leagues::Suspend.call(league: league, participant: participant, until_at: until_at(form),
                            reason: form[:reason], by: current_user)
      done(league, notice: t("league_desk.suspend.done", name: participant.name))
    rescue Leagues::Suspend::Refused => e
      redirect_to back(league), alert: t("league_desk.suspend.refused.#{e.message}")
    end

    def lift
      league, participant = league_and_player
      Leagues::Lift.call(league: league, participant: participant, by: current_user)
      done(league, notice: t("league_desk.suspend.lifted", name: participant.name))
    end

    private

    def league_and_player
      league = staffed_event
      [league, league.event_participants.find(params.expect(:player_id))]
    end

    # The league page's tables are drawn again for everyone (Open a table and Join follow the suspension).
    def done(league, flash)
      Turbo::StreamsChannel.broadcast_refresh_later_to(league, :tables)
      redirect_to back(league), flash
    end

    def back(league) = organizer_league_path(league, tab: "players")

    # 1, 3 or 7 days from now, or the end of the picked day in the league's time zone; nil when neither.
    def until_at(form)
      return form[:days].to_i.days.from_now if form[:days].in?(PRESET_DAYS)
      return unless form[:days] == "date"

      Date.iso8601(form[:until].to_s).in_time_zone.end_of_day
    rescue Date::Error
      nil
    end
  end
end
