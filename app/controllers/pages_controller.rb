# frozen_string_literal: true

# The landing (/): the way to the events, the tour film, the organisers' waiting list and the pairings with
# their four rules and seat figures. Also /fairness, the public seat-fairness report, and
# /privacy, the privacy notice, and /about.
class PagesController < ApplicationController
  allow_unauthenticated_access
  layout "public"

  def home
    @waitlist_signup = WaitlistSignup.new
    @proof = seat_proof
  end

  # /fairness: the seat report of real test tournaments (config/seat_fairness.json, regenerated with
  # RAILS_ENV=test bin/rails grindin:seat_report),
  # one block per round count, Grindin's weighted seats against seats drawn at random.
  def fairness
    @report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    @rounds = @report["rounds"]
    @averages = %w[fair random].index_with { |seating| average_fair_rate(seating) }
    @small = small_rates
  end

  # /privacy: what personal data the site keeps, why, for how long and the visitor's rights (texts in privacy.*).
  def privacy; end

  # /about: where Grindin Station started and what was built (texts in about.*).
  def about; end

  # /developers: how the API is used with a key (module api; ApiKeysHelper#api_addresses).
  def developers; end

  private

  # The landing's two seat figures, from the same report as /fairness: the fair rate with Grindin and with a random
  # draw at 6 rounds (or the longest run when 6 is missing), and how many test tournaments those two come from.
  def seat_proof
    rounds = JSON.parse(Rails.root.join("config/seat_fairness.json").read)["rounds"]
    head = seat_head(rounds)
    { tournaments: rounds[head]["fair"]["tournaments"], headline: seat_figure(head, rounds[head]) }
  end

  # The headline uses 6 rounds, a common cEDH day, or the longest run in the report.
  def seat_head(rounds)
    rounds.key?("6") ? "6" : rounds.keys.max_by(&:to_i)
  end

  def seat_figure(count, block)
    { rounds: count.to_i, fair: block["fair"]["fair_rate"].round(1), random: block["random"]["fair_rate"].round(1) }
  end

  # The smaller tournaments as two averages, under and from SMALL_SPLIT players: each size weighs its players.
  def small_rates
    under, over = @report["small"]["fields"].partition { |field| field["players"].last < Grindin::SeatReport::SMALL_SPLIT }
    { under: fair_rate(under, "fair"), under_random: fair_rate(under, "random"),
      over: fair_rate(over, "fair"), over_random: fair_rate(over, "random") }
  end

  def fair_rate(fields, seating)
    blocks = fields.pluck(seating)
    blocks.sum { |block| block["fair_rate"] * block["players"] } / blocks.sum { |block| block["players"] }
  end

  def average_fair_rate(seating)
    (@rounds.values.sum { |block| block[seating]["fair_rate"] } / @rounds.size).round(1)
  end
end
