# frozen_string_literal: true

# The Elo rates tournaments only, never leagues. The stored ratings are made again at once, and what a rating loses
# with the leagues is not shown as its last change (there was no game). An empty database has nothing to do.
class RateTournamentsOnly < ActiveRecord::Migration[8.1]
  def up
    before = EloRating.pluck(:id, :rating).to_h
    return if before.empty?

    Rankings::Rebuild.call
    moved = EloRating.pluck(:id, :rating).reject { |id, rating| before.fetch(id, rating) == rating }.map(&:first)
    EloRating.where(id: moved).update_all("previous_rating = rating") # rubocop:disable Rails/SkipsModelValidations
  end

  def down = nil
end
