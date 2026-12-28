# frozen_string_literal: true

# config/seat_fairness.json, the public /fairness page: real tournaments through the production pairing, rolled back.
# SEAT_REPORT_PER=500, SEAT_REPORT_SEED=2026, SEAT_REPORT_WORKERS. Each task takes several minutes and writes only its
# own part of the file.
namespace :grindin do # rubocop:disable Metrics/BlockLength -- two tasks and what they share
  desc "Regenerate the seat report: 500 tournaments of 50-60 players per round count (3, 5, 6, 7)"
  task seat_report: :environment do
    report = [3, 5, 6, 7].index_with { |rounds| seat_report_block(rounds) }
    write_seat_report("generated_on" => Date.current.iso8601, "tournaments_per_rounds" => seat_report_options[:per],
                      "players" => [50, 60], "rounds" => report)
  end

  desc "Regenerate the seat report's small tournaments: 500 of 4 rounds per size, from 8 to 39 players"
  task seat_report_small: :environment do
    rounds = Grindin::SeatReport::SMALL_ROUNDS
    fields =
      Grindin::SeatReport::SMALL.map do |players|
        { "players" => players.minmax, **seat_report_block(rounds, players: players) }
      end
    write_seat_report("small" => { "generated_on" => Date.current.iso8601, "rounds" => rounds,
                                   "tournaments" => seat_report_options[:per], "fields" => fields })
  end

  def seat_report_options
    { per: (ENV["SEAT_REPORT_PER"] || 500).to_i, seed: (ENV["SEAT_REPORT_SEED"] || 2026).to_i,
      workers: (ENV["SEAT_REPORT_WORKERS"] || [Etc.nprocessors, 8].min).to_i }
  end

  def seat_report_block(rounds, **field)
    prepare_seat_report
    runs = Grindin::SeatReport.in_processes(rounds: rounds, **field, **seat_report_options)
    Grindin::SeatReport.summarize(rounds, runs).tap do |data|
      puts "#{rounds} rounds #{field[:players]}: " + data.map { |seating, figures|
        "#{seating} spread<=1 #{figures[:fair_rate]}% never1 #{figures[:never_first]}% same3 #{figures[:same_seat]}%"
      }.join(" | ")
    end
  end

  def prepare_seat_report
    abort "grindin:seat_report creates and rolls back tournaments; it never runs in production" if Rails.env.production?

    ActiveJob::Base.queue_adapter = :test
    ActionMailer::Base.perform_deliveries = false
    ActiveModel::SecurePassword.min_cost = true
    Rails.application.eager_load! # once, before the workers fork
  end

  def write_seat_report(part)
    path = Rails.root.join("config/seat_fairness.json")
    path.write("#{JSON.pretty_generate(JSON.parse(path.read).merge(part))}\n")
    puts "wrote #{path}"
  end
end
