# frozen_string_literal: true

module Leagues
  module Tables
    # A league that accepts pods of three (League#pods_of_three): the opener of a waiting table with exactly three
    # players starts it at once instead of waiting for a fourth (Fill, a pod of three).
    class StartWithThree
      def self.call(table:, participant:)
        LeagueTable.transaction do
          table.league.lock!(Round::STEP_LOCK) # first, as Join
          raise NotAllowed, "not_waiting" unless table.reload.waiting?

          table.lock!
          check!(table, participant)
          Fill.call(table: table)
          table
        end
      end

      def self.check!(table, participant) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity -- one line per guard
        raise NotAllowed, "no_pods_of_three" unless table.league.pods_of_three
        raise NotAllowed, "closed" unless table.league.tables_open? # the end date passed, as for Open and Join
        raise NotAllowed, "not_waiting" if !table.waiting? || table.overdue?
        raise NotAllowed, "suspended" if participant.suspended?
        raise NotAllowed, "not_opener" unless table.opener_id == participant.id
        raise NotAllowed, "not_three" unless table.seats.count == 3
      end
      private_class_method :check!
    end
  end
end
