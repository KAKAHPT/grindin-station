# frozen_string_literal: true

class LeaguesController < ApplicationController
  include PublicEvent
  include EventTickets

  skip_before_action :require_authentication

  STANDINGS_PER_PAGE = 20
  FEED_SIZE = 15
  TABLE_PRELOAD = { participants: WhoHelper::WHO, opener: WhoHelper::WHO,
                    pod: [{ round: :results }, { seatings: { event_participant: WhoHelper::WHO } }] }.freeze

  # Public leagues as tickets (upcoming by default, ?filter=past) and the viewer's own running now.
  def index
    @past = params[:filter] == "past"
    @ongoing = ongoing_tickets(League)
    @leagues = ticket_scope(League, past: @past, except: @ongoing)
    @enrolled = enrolled_counts(@leagues.to_a + @ongoing)
  end

  def show
    scope = League.preload(:rounds, cover_attachment: :blob, event_participants: { results: :round, player: :user })
    @league = find_public_league!(scope, params[:id])
    @staff_role = current_user&.staff_role_for(@league)
    return unless @league.play_mode_open_tables?

    @tab = params[:tab].presence_in(%w[tables mine played standings feed]) || "about"
    load_me
    load_registration
    load_tab
  end

  private

  # The viewer's own strip beside the tabs: their entry, place in the standings and how many are ranked.
  def load_me
    @me = my_record or return

    @my_rank = @league.standings_order(ranked).index { |participant| participant.id == @me.id }&.succ
    @ranked_count = ranked.size
  end

  # The league's ranked participants, read once for the whole page.
  def ranked = @ranked ||= @league.ranked_participants

  def load_tab
    case @tab
    when "standings" then load_standings
    when "tables", "mine" then load_tables
    when "played" then load_played
    when "feed" then load_feed
    end
  end

  # The Standings tab, 20 places a page, narrowed by the search box (?q=) with every row keeping its place.
  def load_standings
    order = @league.standings_order(ranked)
    @standings_query = params[:q].to_s.strip.first(60)
    @standings_places = helpers.standings_places(order)
    rows = helpers.standings_matching(order, @standings_query)
    @standings = Kaminari.paginate_array(rows).page(params[:page]).per(STANDINGS_PER_PAGE)
  end

  # The viewer's registration (enrolled, waitlisted or dropped), for the sign-up card.
  def load_registration
    @registration = current_user&.player && @league.event_participants.find do |p|
      p.player_id == current_user.player.id
    end
  end

  # The signed-in player's own entry in the league, for the strip beside the tabs (picture, record, win rate).
  def my_record
    player = current_user&.player or return

    @league.event_participants.find do |participant|
      participant.player_id == player.id && participant.enrolled?
    end
  end

  # The Tables tab: the viewer's own table, the tables waiting for players and the ones being played.
  def load_tables # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity -- three lists from one load
    # Only what is still open: a finished game stays "filled" for good, and has its own tab.
    tables = @league.league_tables.where(state: %w[waiting filled]).left_joins(pod: :round)
      .where(rounds: { finished_at: nil }).preload(TABLE_PRELOAD).order(:created_at).to_a
    @participant = current_user&.player && @league.event_participants.find_by(player: current_user.player)
    @my_table = @participant && tables.find { |table| mine?(table) }
    @waiting = tables.select { |table| table.waiting? && !table.overdue? }
    @in_play = tables.select(&:in_play?)
    load_my_games if @tab == "mine" && @participant
    load_cut if @league.finals? || @league.finished?
  end

  # My round: the viewer's own games as their Player path (place, numbers, one step per game).
  def load_my_games
    order = @league.standings_order(ranked)
    @my_place =
      if @league.finished? && @participant.final_position then @participant.final_position
      else order.index { |participant| participant.id == @participant.id }&.+(1)
      end
    @my_steps = PlayPlayerPath.call(@league, @participant)
  end

  # The top cut's rounds, latest first, and the viewer's own table still to finish in the round being played.
  def load_cut
    @cut_rounds = LeagueCutRound.where(event: @league).order(number: :desc)
      .preload(:results, pods: { seatings: { event_participant: WhoHelper::WHO } }).to_a
    round = @cut_rounds.find { |cut| cut.finished_at.nil? }
    @my_cut_round = round
    @my_cut_pod = @participant && round&.pods&.find { |pod| cut_seat_open?(round, pod) }
  end

  def cut_seat_open?(round, pod)
    seated = pod.seatings.map(&:event_participant_id)
    seated.include?(@participant.id) && round.results.none? { |result| seated.include?(result.event_participant_id) }
  end

  # The Completed rounds tab: the games with a final result, latest first.
  def load_played # rubocop:disable Metrics/AbcSize
    @participant = current_user&.player && @league.event_participants.find_by(player: current_user.player)
    @played = @league.league_tables.filled.joins(pod: :round).where.not(rounds: { finished_at: nil })
      .order("rounds.finished_at DESC").preload(TABLE_PRELOAD).page(params[:page]).per(24)
  end

  # The Feed tab: the league's latest results (each finished game and who won it), newest first.
  def load_feed
    @feed = @league.league_tables.filled.joins(pod: :round).where.not(rounds: { finished_at: nil })
      .order("rounds.finished_at DESC").preload(TABLE_PRELOAD).limit(FEED_SIZE).to_a
  end

  # Waiting with the viewer in it, or full with the viewer seated and no final result yet.
  def mine?(table)
    seated = table.participants.any? { |participant| participant.id == @participant.id }
    seated && (table.waiting? ? !table.overdue? : table.in_play?)
  end
end
