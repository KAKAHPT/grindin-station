# frozen_string_literal: true

# The games a rating was made of before the latest tournament, beside the rating of then (previous_rating): the
# leaderboard tells from both how many places each player moved. The stored ratings are made again at once, so the
# places are right from the first page. An empty database has nothing to do.
class AddPreviousGamesToEloRatings < ActiveRecord::Migration[8.1]
  def up
    add_column :elo_ratings, :previous_games, :integer, default: 0, null: false
    EloRating.reset_column_information
    Rankings::Rebuild.call if EloRating.exists?
  end

  def down = remove_column(:elo_ratings, :previous_games)
end
