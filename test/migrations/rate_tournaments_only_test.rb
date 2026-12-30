# frozen_string_literal: true

require "test_helper"
require_relative "../support/rankings_fixture"
require Rails.root.join("db/migrate/20261230220000_rate_tournaments_only")

class RateTournamentsOnlyTest < ActiveSupport::TestCase
  include RankingsFixture

  test "ratings kept from leagues go, and what goes is nobody's last change" do
    build_rankings_world
    untouched = rating_of(@bruno).attributes
    ana = rating_of(@ana)
    rated = ana.rating
    ana.update_columns(rating: rated + 80, games: 9, wins: 9) # rubocop:disable Rails/SkipsModelValidations

    migrate

    now = rating_of(@ana)
    assert_equal [rated, rated, 2, 2], [now.rating, now.previous_rating, now.games, now.wins]
    assert_equal untouched.slice("rating", "previous_rating"),
                 rating_of(@bruno).attributes.slice("rating", "previous_rating")
  end

  test "a database without ratings is left alone" do
    migrate

    assert_not EloRating.exists?
  end

  private

  def migrate = ActiveRecord::Migration.suppress_messages { RateTournamentsOnly.new.up }

  def rating_of(user) = EloRating.find_by!(player: user.player, season: @this_year, play: "multiplayer")
end
