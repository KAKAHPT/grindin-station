# frozen_string_literal: true

module Leagues
  # A league game got its result (reported and confirmed, entered or corrected by the organizer). The first
  # time, the game's round is stamped as ended and its players are free for another table; every time, the
  # league's scores are replayed. Called by Results::Apply for LeagueGameRound pods.
  module SettlePod
    def self.call(pod) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength
      pod = Pod.find(pod.id) # fresh: the caller's copy may hold the results as they were before
      league = pod.round.event
      first_time = pod.finished? && pod.round.finished_at.nil?
      # One game at a time: two finished at the same instant each saw the other still in play.
      League.transaction do
        # The game's table before the league, when it will be written (#close): RequestCorrection takes them so.
        pod.league_table&.then { |table| table.lock! if table.cancel_pending? }
        league.lock!(Round::STEP_LOCK)
        close(pod) if pod.finished?
        Scoring::PointWager.new(league).recalculate_all!
        Lifecycle.settle_closing(league)
      end
      Discord::SyncTableJob.later(pod.league_table)
      Discord::PostStandingsJob.after_game(league) if first_time
    end

    def self.close(pod)
      now = Time.current
      pod.round.update_columns(finished_at: now, updated_at: now) if pod.round.finished_at.nil? # rubocop:disable Rails/SkipsModelValidations
      table = pod.league_table or return

      table.release_seats!
      # A result everyone accepted answers a cancellation request still waiting.
      table.update!(cancel_state: "refused", cancel_decided_at: now) if table.cancel_pending?
    end
    private_class_method :close
  end
end
