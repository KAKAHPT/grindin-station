# frozen_string_literal: true

# The account's "Results on my profile" switch: shown by default.
class AddShowResultsToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :show_results, :boolean, default: true, null: false
  end
end
