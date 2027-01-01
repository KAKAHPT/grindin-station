# frozen_string_literal: true

# Requests of the same instant on real connections, for a test without a wrapping transaction.
module BehindEachOther
  private

  # Somebody else has the table for a moment: the first request waits for it, then the second one.
  def behind_each_other(*acts, table: @pod)
    Pod.transaction do
      Pod.where(id: table).order(:id).lock.load
      acts.each_with_object([]) do |act, threads|
        threads << Thread.new { Rails.application.executor.wrap(&act) }
        Timeout.timeout(20) { sleep 0.02 until waiting >= threads.count(&:alive?) }
      end
    end.each(&:join)
  end

  # Inside a transaction the activity is read once and kept, unless it is cleared.
  def waiting
    Pod.connection.execute("SELECT pg_stat_clear_snapshot()")
    Pod.connection.uncached do
      Pod.connection.select_value(<<~SQL.squish)
        SELECT count(*) FROM pg_stat_activity WHERE datname = current_database() AND wait_event_type = 'Lock'
      SQL
    end
  end
end
