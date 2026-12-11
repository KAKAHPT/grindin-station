# frozen_string_literal: true

class Circuit < ApplicationRecord
  scope :for_organizer, ->(organizer) { where(event_organizer: organizer) }
  scope :featured, -> { where(featured: true) }
  # What an organizer list card shows: the banner and the events (count and period).
  scope :for_cards, -> { with_attached_banner.preload(:events) }

  has_many :events, dependent: :nullify
  has_many :tournaments, dependent: :nullify
  has_many :leagues, dependent: :nullify
  has_many :circuit_standings, dependent: :destroy
  has_many :circuit_requests, dependent: :destroy
  belongs_to :event_organizer

  # The organizer's banner for the circuit, behind its card on /circuits and its page header.
  has_one_attached :banner do |attachable|
    attachable.variant :card, resize_to_fill: [800, 300]
    attachable.variant :wide, resize_to_fill: [1600, 400]
  end
  validate :banner_type_and_size
  validate :points_rules_valid
  validate :ends_after_start

  # What a circuit card shows besides its events, per circuit id, over the given events: the different players
  # entered (a person in three events counts once; the waiting list is left out) and the season (the year of the
  # latest event).
  def self.card_figures(events)
    players = EventParticipant.where(waitlisted: false, event_id: events.select(:id)).joins(:event)
      .group("events.circuit_id").distinct.count(:player_id)
    seasons = events.group(:circuit_id).maximum(:start_time).transform_values { |time| time&.year }
    { players: players, seasons: seasons }
  end

  def standings
    circuit_standings.ranked
  end

  # The season the organizer set through the circuit's dates: "2027", or "2026/27" across two years; nil without
  # dates (the cards then read the year of the latest event).
  def season
    years = [starts_on, ends_on].compact.map(&:year).uniq
    return if years.empty?

    years.size == 1 ? years.first.to_s : "#{years.first}/#{years.last.to_s.last(2)}"
  end

  # The period the circuit runs: the organizer's dates when both are set, else from its first event's start to its
  # last event's end (nil without dated events).
  def period
    starts_on && ends_on ? [starts_on, ends_on] : events_period
  end

  def events_period
    dated = events.select(&:start_time)
    return if dated.empty?

    [dated.map(&:start_time).min, dated.map { |event| event.end_time || event.start_time }.max]
  end

  # "Add existing event": the organizer's own events not in this circuit yet (canceled ones left out).
  def addable_events(organizer)
    own = Event.for_organizer(organizer).where.not(state: Tournament.states.fetch("canceled"))
    own.where(circuit_id: nil).or(own.where.not(circuit_id: id))
  end

  # The organizer's points rules (Circuits::Rules).
  def rules = Circuits::Rules.new(points_rules)

  private

  def ends_after_start
    errors.add(:ends_on, :before_start) if starts_on && ends_on && ends_on < starts_on
  end

  def points_rules_valid
    rules.errors.each { |error| errors.add(:points_rules, :invalid, message: error) }
  end

  def banner_type_and_size
    return unless banner.attached?

    errors.add(:banner, :content_type) unless User::AVATAR_TYPES.include?(banner.blob.content_type)
    errors.add(:banner, :too_big) if banner.blob.byte_size > User::BANNER_MAX_SIZE
  end
end
