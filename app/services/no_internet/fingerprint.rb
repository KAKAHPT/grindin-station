# frozen_string_literal: true

require "digest"
require "json"

module NoInternet
  # A short code of everything an event's pairing depends on: the same code means the same tournament. The laptop
  # makes it after each action, the site from the database, and the way back compares the two.
  # Left out on purpose: names, dates, decks, players' unconfirmed reports, who recorded a result, how a seat was
  # chosen, the waiting list (it does not play), and the ids of rounds and tables, never the same on both sides.
  #
  # offline/engine.rb loads this same file, so the two sides cannot drift: only .of and .data ask the database.
  module Fingerprint
    extend self

    EVENT = %i[state seed points_win points_draw points_loss points_bye swiss_rounds_count top_cut_size pairing_mode
               uneven_field].freeze
    ROUND = %i[number type published started_at finished_at].freeze

    def of(event) = digest(data(event))

    def digest(data) = Digest::SHA256.hexdigest(JSON.generate(data))

    # What the code is made of, in words, to show where two versions differ. Always read fresh, in six queries.
    def data(event)
      ActiveRecord::Base.uncached do
        settings = Tournament.where(id: event.id).pick(*EVENT)
        players = EventParticipant.where(event_id: event.id, waitlisted: false, left_waitlist: false)
        compose(settings: settings, players: players.pluck(:id, :dropped, :fixed_table), rounds: rounds(event.id))
      end
    end

    # settings: the values of EVENT; players: [id, dropped, fixed table]; rounds: hashes of number, type, published,
    # started_at, finished_at, tables ([number, size, [[seat, player id]]]) and results ([player id, type]).
    def compose(settings:, players:, rounds:)
      { "event" => EVENT.map(&:to_s).zip(settings).to_h,
        "players" => players.sort_by(&:first).to_h { |id, *player| [id, player_data(*player)] },
        "rounds" => rounds.sort_by { |round| round[:number] }.map { |round| round_data(round) } }
    end

    private

    def player_data(dropped, fixed_table) = { "dropped" => dropped == true, "fixed_table" => fixed_table }

    def round_data(round) # rubocop:disable Metrics/AbcSize -- one line per part
      { "number" => round[:number], "type" => round[:type], "published" => round[:published] == true,
        "started" => !round[:started_at].nil?, "closed" => !round[:finished_at].nil?,
        "tables" => round[:tables].sort_by(&:first).map do |number, size, seats|
          { "number" => number, "size" => size, "seats" => seats.sort_by(&:first).map(&:last) }
        end,
        "results" => round[:results].sort_by(&:first).to_h }
    end

    def rounds(event_id)
      tables, results = tables_and_results(event_id)
      Round.where(event_id: event_id).pluck(:id, *ROUND).map do |id, *row|
        { **ROUND.zip(row).to_h, tables: tables.fetch(id, []), results: results.fetch(id, []) }
      end
    end

    # Both by the id of their round.
    def tables_and_results(event_id) # rubocop:disable Metrics/AbcSize -- one query per line
      here = { rounds: { event_id: event_id } }
      seats = grouped(Seating.joins(pod: :round).where(here).pluck(:pod_id, :order, :event_participant_id))
      tables = grouped(Pod.joins(:round).where(here).pluck(:round_id, :number, :size, :id))
      tables.each_value { |rows| rows.map! { |number, size, id| [number, size, seats.fetch(id, [])] } }
      [tables, grouped(Result.current.joins(:round).where(here).pluck(:round_id, :event_participant_id, :type))]
    end

    # [[key, a, b], ...] -> { key => [[a, b], ...] }
    def grouped(rows) = rows.group_by(&:first).transform_values { |list| list.map { |row| row.drop(1) } }
  end
end
