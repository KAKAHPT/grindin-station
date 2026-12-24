# frozen_string_literal: true

module NoInternet
  # One write of a whole tournament on the site, or a try of it: one transaction that holds the event, in silence.
  # Interrupted anywhere, nothing of it stays.
  module SiteWrite
    TRIES = 5

    # Runs the block with the event held; undone afterwards unless keep.
    def self.call(event_id, keep:, &block) # rubocop:disable Metrics/MethodLength -- one transaction
      result = nil
      Quiet.keep do
        again_after_deadlock do
          Tournament.transaction(requires_new: true) do
            hold(event_id)
            result = ActiveRecord::Base.uncached(&block)
            raise ActiveRecord::Rollback unless keep
          end
        end
      end
      result
    end

    # The event, its tables, rounds and players: whoever is writing one of them did it before (the comparison sees it)
    # or waits and does it after. The event first, as every step (Round#close!), then a table before its round, as
    # Infraction. Not FOR UPDATE at first (Round::STEP_LOCK): whoever has a table already may still write the line of
    # the audit that points at the event. Once they are through, the event is held against new rows too, before
    # anything is written: a drop asks for that lock half way, when somebody could be waiting for us.
    def self.hold(event_id)
      Tournament.lock(Round::STEP_LOCK).find(event_id)
      rounds = Round.where(event_id: event_id)
      [Pod.where(round_id: rounds.select(:id)), rounds, EventParticipant.where(event_id: event_id)].each do |rows|
        rows.order(:id).lock(Round::STEP_LOCK).pluck(:id)
      end
      Tournament.lock.find(event_id)
    end

    # A deadlock with somebody working online undid everything: from the start again.
    def self.again_after_deadlock
      tries = 0
      begin
        yield
      rescue ActiveRecord::TransactionRollbackError
        raise if (tries += 1) >= TRIES || Tournament.connection.transaction_open?

        sleep(0.05 * tries)
        retry
      end
    end
    private_class_method :hold, :again_after_deadlock
  end
end
