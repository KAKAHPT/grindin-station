# frozen_string_literal: true

require "test_helper"
require_relative "../support/rankings_fixture"
require Rails.root.join("db/migrate/20270101180000_add_previous_games_to_elo_ratings")

# The ratings are made again with the column, so the places moved are right before the nightly rebuild.
class AddPreviousGamesToEloRatingsTest < ActiveSupport::TestCase
  include RankingsFixture

  test "the games before the latest tournament are there at once" do
    build_rankings_world
    rating = EloRating.find_by!(player: @ana.player, season: @this_year, play: "multiplayer")
    kept = [rating.rating, rating.previous_games]
    assert_equal 1, rating.previous_games

    ActiveRecord::Migration.suppress_messages do
      AddPreviousGamesToEloRatings.new.down
      AddPreviousGamesToEloRatings.new.up
    end

    now = EloRating.find_by!(player: @ana.player, season: @this_year, play: "multiplayer")
    assert_equal kept, [now.rating, now.previous_games]
  ensure
    EloRating.reset_column_information
  end
end
