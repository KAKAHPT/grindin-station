# frozen_string_literal: true

class Circuit < ApplicationRecord
  include PictureLimits

  # Not of an organizer an admin keeps off the site.
  scope :shown, -> { where.not(event_organizer_id: EventOrganizer.hidden_by_admin.select(:id)) }
  # On an event's own page: one kept off the site itself names any circuit.
  scope :shown_beside, ->(event) { event.kept_off_site? ? all : shown }

  scope :for_organizer, ->(organizer) { where(event_organizer: organizer) }
  scope :featured, -> { where(featured: true) }
  # What an organizer list card shows: the banner and the events (count and period).
  scope :for_cards, -> { with_attached_banner.preload(:events) }

  has_many :events, dependent: :nullify
  has_many :tournaments, dependent: :nullify
  has_many :leagues, dependent: :nullify
  has_many :circuit_standings, dependent: :destroy
  has_many :circuit_requests, dependent: :destroy
  has_many :saved_circuits, dependent: :delete_all
  belongs_to :event_organizer
  # How the circuit ends (2026-12-17): the first of the standings is champion, or the top final_spots of the
  # standings are invited to a final tournament whose winner is champion. The final is linked, never a circuit event.
  ENDINGS = %w[standings final].freeze
  FINAL_SPOTS = (1..512)
  belongs_to :final_event, class_name: "Tournament", optional: true, inverse_of: :final_circuit
  has_many :final_removals, class_name: "CircuitFinalRemoval", dependent: :delete_all

  # The organizer's banner for the circuit, behind its card on /circuits and its page header.
  has_one_attached :banner do |attachable|
    attachable.variant :card, resize_to_fill: [800, 300]
    attachable.variant :wide, resize_to_fill: [1600, 400]
  end
  validate :banner_type_and_size
  limits_pixels_of :banner
  validate :points_rules_valid
  validate :ends_after_start
  validates :ending, inclusion: { in: ENDINGS }
  with_options if: :final? do
    validates :final_event, :final_spots, presence: true
    validates :final_spots, numericality: { only_integer: true, in: FINAL_SPOTS }, allow_nil: true
    validate :final_event_allowed
  end

  # What a circuit card shows besides its events, per circuit id, over the given events: the different players
  # entered (a person in three events counts once; the waiting list is left out) and the season (the year of the
  # latest event).
  def self.card_figures(events)
    players = EventParticipant.where(waitlisted: false, event_id: events.select(:id)).joins(:event)
      .group("events.circuit_id").distinct.count(:player_id)
    seasons = events.group(:circuit_id).maximum(Arel.sql(Event::SEASON_SQL))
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
    own = own.where(circuit_id: nil).or(own.where.not(circuit_id: id))
    final_event_id ? own.where.not(id: final_event_id) : own
  end

  # The organizer's points rules (Circuits::Rules).
  def rules = Circuits::Rules.new(points_rules)

  def final? = ending == "final"

  # The circuit's champion when it ends in a final: the final's winner once it is finished (spec call 6: the player
  # the tournament's own standings crown with the trophy).
  def final_champion
    return unless final? && final_event&.finished?

    final_event.event_participants.where(final_position: 1).order(:id).preload(player: :user).first
  end

  # The tournaments other circuits made their final.
  def self.finals_besides(circuit) = where.not(id: circuit.id).where.not(final_event_id: nil).select(:final_event_id)

  # A final is a tournament still to play: not started yet.
  FINAL_STATES = %w[draft registration_open registration_closed].freeze

  # The tournaments the organizer may make this circuit's final: their own, not started yet, not events of this
  # circuit and no other circuit's final, and always the current final (also once it is played or canceled, so a
  # save keeps it); newest first.
  def self.final_choices(organizer, circuit)
    candidates = Tournament.where(id: final_candidates(organizer, circuit).select(:id))
    candidates.or(Tournament.where(id: circuit.final_event_id)).order(start_time: :desc)
  end

  def self.final_candidates(organizer, circuit)
    own = Tournament.for_organizer(organizer).where(state: FINAL_STATES).where.not(id: finals_besides(circuit))
    circuit.id ? own.where(circuit_id: nil).or(own.where.not(circuit_id: circuit.id)) : own
  end
  private_class_method :final_candidates

  private

  # The final is one of the organizer's own tournaments, outside this circuit, and no other circuit's final.
  def final_event_allowed
    return unless final_event

    errors.add(:final_event, :not_yours) unless final_event.event_organizer_id == event_organizer_id
    errors.add(:final_event, :in_circuit) if persisted? && final_event.circuit_id == id
    errors.add(:final_event, :taken) if final_taken_elsewhere?
  end

  def final_taken_elsewhere? = Circuit.where(final_event_id: final_event_id).where.not(id: id).exists?

  def ends_after_start
    errors.add(:ends_on, :before_start) if starts_on && ends_on && ends_on < starts_on
  end

  def points_rules_valid
    rules.errors.each { |error| errors.add(:points_rules, :invalid, message: error) }
    return unless points_rules_changed? && rules.tiers.size > Circuits::Rules::MAX_TIERS

    errors.add(:points_rules, :invalid, message: "tiers.too_many")
  end

  def banner_type_and_size
    return unless banner.attached?

    errors.add(:banner, :content_type) unless User::AVATAR_TYPES.include?(banner.blob.content_type)
    errors.add(:banner, :too_big) if banner.blob.byte_size > User::BANNER_MAX_SIZE
  end
end
