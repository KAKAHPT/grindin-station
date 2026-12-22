# frozen_string_literal: true

# What the site itself says on a judge call (a contested result, two reports that differ), as data: the Judge Center
# writes the sentence in the reader's language. The reason keeps what a person typed.
class AddDetailsToJudgeCalls < ActiveRecord::Migration[8.1]
  def change
    add_column :judge_calls, :details, :jsonb, default: [], null: false
  end
end
