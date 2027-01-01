# frozen_string_literal: true

require_relative "community_world"

# A team of accounts with a player each, for the tests of its public page.
module TeamWorld
  include CommunityWorld

  # The first one is the captain; each came a minute after the one before.
  def team_of(*players, name: "Mesa Quatro", **attributes)
    Team.create!(name: name, owner: players.first.user, **attributes).tap do |team|
      players.each.with_index do |player, minute|
        team.memberships.create!(user: player.user, status: "accepted", created_at: 1.day.ago + minute.minutes)
      end
    end
  end

  # These players through a cut round of a finished tournament.
  def through_the_cut(event, *players)
    SingleEliminationRound.insert({ event_id: event.id, number: 1 }) # rubocop:disable Rails/SkipsModelValidations -- no pod job
    round = event.rounds.find_by!(type: "SingleEliminationRound")
    players.each do |player|
      Advance.create!(round: round, event_participant: event.event_participants.find_by!(player: player))
    end
  end

  # SQL statements run by the block, a repeated one too.
  def queries_of(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) }
    ActiveRecord::Base.uncached { ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block) }
    count
  end
end
