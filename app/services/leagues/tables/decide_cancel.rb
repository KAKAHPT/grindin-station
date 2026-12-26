# frozen_string_literal: true

module Leagues
  module Tables
    # The organizer answers a cancellation request. Approved: the game is removed (round, pod, seats and any
    # result), counts for nothing and its players are free. Refused: the table stays and must be reported.
    class DecideCancel
      def self.call(table:, by:, approve:) = new(table, by, approve).call

      # The organizer cancels a full table still to finish on their own, with a reason (nobody asked).
      def self.void(table:, by:, reason:) = new(table, by, true).void(reason)

      def initialize(table, by, approve)
        @table = table
        @by = by
        @approve = approve
      end

      def call
        LeagueTable.transaction do
          hold
          raise NotAllowed, "nothing_pending" unless @table.cancel_pending?

          users = @table.pod.users.pluck(:id)
          @approve ? approve : @table.update!(cancel_state: "refused", **decided)
          Audit.record(:league_table_cancel_decided, actor: @by, subject: @table, event: @table.league,
                                                     approved: @approve, reason: @table.cancel_reason)
          Notify.create_for(users, kind: "league_cancel_#{@approve ? 'approved' : 'refused'}", subject: @table.league)
          @table
        end
      end

      def void(reason) # rubocop:disable Metrics/AbcSize,Metrics/MethodLength
        LeagueTable.transaction do
          hold
          raise NotAllowed, "not_in_play" unless @table.in_play?
          raise NotAllowed, "reason_required" if reason.to_s.strip.empty?

          users = @table.pod.users.pluck(:id)
          @table.update!(cancel_reason: reason.to_s.strip) unless @table.cancel_pending?
          approve
          Audit.record(:league_table_cancel_decided, actor: @by, subject: @table, event: @table.league,
                                                     approved: true, reason: @table.cancel_reason)
          Notify.create_for(users, kind: "league_cancel_approved", subject: @table.league)
          @table
        end
      end

      private

      # The game, its table, then the league (#approve), as whoever reports takes them (Results::Report,
      # Leagues::SettlePod): in another order the two stopped each other.
      def hold
        Pod.lock.where(id: @table.pod_id).pick(:id) if @table.pod_id
        @table.lock!
      end

      def decided = { cancel_decided_by: @by, cancel_decided_at: Time.current }

      # A correction still waiting ends with the game: closed by the cancellation, not answered.
      def void_correction
        return {} unless @table.correction_pending?

        { correction_state: "void", correction_decided_by: @by, correction_decided_at: Time.current }
      end

      def approve
        league = @table.league.lock!(Round::STEP_LOCK)
        round = @table.pod.round
        # Their notices of this table (it is full, a result to confirm) would be left without it.
        Notification.where(subject: @table.pod).delete_all
        @table.release_seats!
        @table.update!(state: "cancelled", cancel_state: "approved", pod: nil, **decided, **void_correction)
        round.destroy!
        Scoring::PointWager.new(league).recalculate_all!
        Lifecycle.settle_closing(league)
      end
    end
  end
end
