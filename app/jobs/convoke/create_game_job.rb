# frozen_string_literal: true

module Convoke
  # Makes a full league table's online game on Convoke (when the league's Discord setup has Convoke on and this
  # site has a key) and keeps its link on the table; its Discord message then shows "Play online". Tried three
  # times; after that the table is marked so its message says to paste a link with /link.
  class CreateGameJob < ApplicationJob
    queue_as :default
    self.enqueue_after_transaction_commit = true # a worker must see the change that asked for it
    limits_concurrency to: 1, key: ->(table_id) { "convoke-table-#{table_id}" }, duration: 2.minutes
    retry_on Convoke::Unavailable, attempts: 3, wait: 5.seconds do |job, _error|
      LeagueTable.find_by(id: job.arguments.first)&.then { |table| job.give_up(table) }
    end

    def self.later(table)
      perform_later(table.id) if wanted?(table)
    end

    def self.wanted?(table)
      link = table.league&.discord_link
      Convoke.configured? && Features.on?(:discord) && link&.ready? && link.convoke
    end

    def perform(table_id) # rubocop:disable Metrics/AbcSize -- the guard lists every reason not to ask Convoke
      table = LeagueTable.includes(:league).find_by(id: table_id) or return
      return unless table.filled? && table.game_url.blank? && !table.pod&.finished? && self.class.wanted?(table)

      game = Client.new.create_game(table, table.league.discord_link)
      table.update!(game_url: game[:url], game_password: game[:password], game_link_source: "convoke")
    end

    def give_up(table)
      table.update!(game_link_source: "failed") if table.game_url.blank?
    end
  end
end
