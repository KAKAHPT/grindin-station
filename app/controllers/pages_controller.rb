# frozen_string_literal: true

# The landing (/), owner's option A order (2026-12-14): the next tournaments (featured first, See all events leading
# to /events), the pairings with the wheel film and the four rules, the organisers' waiting list and the tour film.
# Also /fairness, the public seat-fairness report, and
# /privacy, the privacy notice.
class PagesController < ApplicationController
  include EventTickets

  allow_unauthenticated_access
  layout "public"

  HOME_EVENTS = 3

  # An event whose date is still to be announced and whose estimate went by comes after the ones with a date.
  ESTIMATE_GONE = Arel.sql("(events.date_tba AND events.end_time < CURRENT_TIMESTAMP)")

  # Not over (Event.not_over); draft and canceled ones are left out.
  def self.listed_tournaments = Tournament.visible.listed.not_over

  def home
    @events = self.class.listed_tournaments.order(featured: :desc).order(ESTIMATE_GONE, :start_time)
      .limit(HOME_EVENTS).to_a
    @enrolled = ticket_counts(@events)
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
  end

  # /privacy: what personal data the site keeps, why, for how long and the visitor's rights (texts in privacy.*).
  def privacy; end

  private

  # The landing's two seat figures, from the same report as /fairness: the fair rate with Grindin and with a random
  # draw at 6 rounds (or the longest run when 6 is missing), and how many test tournaments the report ran.
  def seat_proof
    report = JSON.parse(Rails.root.join("config/seat_fairness.json").read)
    rounds = report["rounds"]
    head = seat_head(rounds)
    { tournaments: report["tournaments_per_rounds"] * rounds.size, headline: seat_figure(head, rounds[head]) }
  end

  # The headline uses 6 rounds, a common cEDH day, or the longest run in the report.
  def seat_head(rounds)
    rounds.key?("6") ? "6" : rounds.keys.max_by(&:to_i)
  end

  def seat_figure(count, block)
    { rounds: count.to_i, fair: block["fair"]["fair_rate"].round(1), random: block["random"]["fair_rate"].round(1) }
  end

  def average_fair_rate(seating)
    (@rounds.values.sum { |block| block[seating]["fair_rate"] } / @rounds.size).round(1)
  end

  # One preload, the latest published rounds and one count for the landing's tickets.
  def ticket_counts(events)
    associations = [{ cover_attachment: :blob }, { event_organizer: { user: { avatar_attachment: :blob } } }]
    # The covers and the organizers' pictures are one attachments query each: alike enough to read as an N+1.
    Prosopite.pause
    ActiveRecord::Associations::Preloader.new(records: events, associations: associations).call
    Prosopite.resume
    Event.load_latest_published_round_numbers(events)
    EventParticipant.counts(events.map(&:id))
  end
end
