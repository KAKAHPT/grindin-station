# frozen_string_literal: true

# What a player does at a league's tables (the Tables tab of the league page): open one, join, leave, close,
# and at a full table report the result, ask for a correction, ask to cancel it and start its clock.
class LeagueTablesController < ApplicationController
  include PublicEvent
  include SameMoment

  before_action :load_league
  before_action :load_table, except: :create

  # Each of these reloads the tables for everyone looking at the league.
  rate_limit to: 30, within: 10.minutes, only: %i[create join leave close], by: -> { current_user.id },
             with: -> { redirect_to league_path(params[:league_id]), alert: t("flash.alert.try_again_later") }

  rescue_from Leagues::Tables::NotAllowed do |error|
    redirect_back_or_to tables_tab, alert: t("leagues.tables.not_allowed.#{error.message}")
  end
  rescue_from Results::NotAllowed do |error|
    redirect_to tables_tab, alert: t("results.not_allowed.#{error.message}")
  end

  def create
    Leagues::Tables::Open.call(league: @league, participant: participant)
    done("opened")
  end

  def join
    Leagues::Tables::Join.call(table: @table, participant: participant)
    done(@table.reload.filled? ? "filled" : "joined")
  end

  def leave
    Leagues::Tables::Leave.call(table: @table, participant: participant!)
    done("left")
  end

  def close
    Leagues::Tables::Close.call(table: @table, participant: participant!)
    done("closed")
  end

  # Pods of three: the opener starts their table of three without waiting for a fourth.
  def start_three
    Leagues::Tables::StartWithThree.call(table: @table, participant: participant!)
    done("filled")
  end

  # A player reports their own win ("win") or a draw ("draw"); nobody reports a win for someone else.
  # The game closes at once or, in a league that asks for it, waits for another player's confirmation.
  def report
    closed = Leagues::Tables::Report.call(table: @table, participant: participant!, result: params[:result])
    # A closed game is in Completed rounds (where a correction is asked); one to confirm stays in My round.
    redirect_to league_path(@league.slug, tab: closed ? "played" : "mine", locale: params[:locale]),
                bell_notice: t("leagues.tables.notices.#{closed ? 'reported' : 'reported_pending'}")
  end

  # Another player of the table confirms the reported result: the game closes.
  def confirm
    Results::Confirm.call(pod: pod!, participant: participant!)
    Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
    redirect_to league_path(@league.slug, tab: "played", locale: params[:locale]),
                bell_notice: t("leagues.tables.notices.confirmed")
  end

  # The reported result is wrong: the player asks the staff to correct it.
  def correction
    Leagues::Tables::RequestCorrection.call(table: @table, participant: participant!, reason: params[:reason])
    Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
    redirect_to league_path(@league.slug, tab: pod!.finished? ? "played" : "mine", locale: params[:locale]),
                bell_notice: t("leagues.tables.notices.correction_requested")
  end

  def cancel
    Leagues::Tables::RequestCancel.call(table: @table, participant: participant!, reason: params[:reason])
    done("cancel_requested")
  end

  def clock
    raise Leagues::Tables::NotAllowed, "not_member" unless pod!.seated?(participant!)
    # Already running: the same answer, without reloading everyone's page again.
    return redirect_to(tables_tab, bell_notice: t("leagues.tables.notices.clock_started")) if pod!.clock_started_at

    pod!.update!(clock_started_at: Time.current)
    done("clock_started")
  end

  # Call a judge from the table's live counter (Judge Center on): the league's organizer and judges are told; a
  # second call while one is open changes nothing.
  def judge
    raise Leagues::Tables::NotAllowed, "no_judge_center" unless @league.judge_center_enabled

    pod = pod!
    raise Leagues::Tables::NotAllowed, "not_member" unless pod.seated?(participant!)

    unless pod.open_judge_call?
      JudgeCalls::Open.call(event: @league, pod: pod, participant: participant, reason: t("play.judge_requested"))
    end
    redirect_to league_path(@league.slug, tab: "mine", locale: params[:locale]),
                bell_notice: t("play.notices.judge_called")
  end

  private

  def load_league
    @league = ensure_public!(League.find(params.expect(:league_id)))
  end

  def load_table
    @table = @league.league_tables.find(params.expect(:id))
  end

  # The signed-in player's registration in the league, or nil.
  def participant
    @participant ||= current_user.player && @league.event_participants.find_by(player: current_user.player)
  end

  def participant! = participant || raise(Leagues::Tables::NotAllowed, "not_enrolled")

  def pod! = @table.pod || raise(Leagues::Tables::NotAllowed, "not_in_play")

  # "My round" while the player sits at a table, the list of tables otherwise.
  def tables_tab
    seated = participant && LeagueTableSeat.active.exists?(event_participant_id: participant.id)
    league_path(@league.slug, tab: seated ? "mine" : "tables", locale: params[:locale])
  end

  def page_again = tables_tab

  # Everyone looking at the league's tables sees the change.
  def done(key)
    Turbo::StreamsChannel.broadcast_refresh_later_to(@league, :tables)
    redirect_to tables_tab, bell_notice: t("leagues.tables.notices.#{key}")
  end
end
