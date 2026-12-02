# frozen_string_literal: true

# Judge Center stopwatch: the judge starts it on reaching the table and stops it when done; the time measured can
# be given to the table as extra time, once (time_given, in minutes).
class AddTableTimerToJudgeCalls < ActiveRecord::Migration[8.1]
  def change
    change_table :judge_calls, bulk: true do |t|
      t.datetime :timer_started_at
      t.datetime :timer_stopped_at
      t.integer :time_given
    end
  end
end
