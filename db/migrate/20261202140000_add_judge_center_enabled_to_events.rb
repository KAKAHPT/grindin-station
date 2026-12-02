# frozen_string_literal: true

# An event's organizer can turn the Judge Center off (small events without judges): players then get no
# Call a judge button and the Judge Center tab only shows the calls a contested result opens.
class AddJudgeCenterEnabledToEvents < ActiveRecord::Migration[8.1]
  def change
    add_column :events, :judge_center_enabled, :boolean, default: true, null: false
  end
end
