# frozen_string_literal: true

# The landing (/): the featured tournaments (up to nine, with See all events leading to /events), how it works,
# the fair-seats story and the organisers' waiting list. Also /fairness, the public seat-fairness report, and
# /privacy, the privacy notice.
class PagesController < ApplicationController
  include EventTickets

  allow_unauthenticated_access
  layout "public"

  FEATURED_LIMIT = 9

  # Not over yet by its dates, or running now (a live swiss or cut); finished, draft and canceled ones are left out.
  def self.listed_tournaments
    Tournament.visible.where.not(state: :finished).merge(Tournament.not_ended.or(Tournament.ongoing))
  end

  def home
    @featured = self.class.listed_tournaments.where(featured: true).order(:start_time).limit(FEATURED_LIMIT).to_a
    @enrolled = ticket_counts(@featured)
    @waitlist_signup = WaitlistSignup.new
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

  def average_fair_rate(seating)
    (@rounds.values.sum { |block| block[seating]["fair_rate"] } / @rounds.size).round(1)
  end

  # One preload, the latest published rounds and one count for the featured tickets.
  def ticket_counts(events)
    associations = [{ cover_attachment: :blob }, { event_organizer: { user: { avatar_attachment: :blob } } }]
    # The covers and the organizers' pictures are one attachments query each: alike enough to read as an N+1.
    Prosopite.pause
    ActiveRecord::Associations::Preloader.new(records: events, associations: associations).call
    Prosopite.resume
    Event.load_latest_published_round_numbers(events)
    EventParticipant.enrolled.where(event_id: events.map(&:id)).group(:event_id).count
  end
end
