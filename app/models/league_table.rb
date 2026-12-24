# frozen_string_literal: true

# A table of a league opened by a player. It waits for players (state waiting); the 4th one turns it into a
# pod that counts for the league (filled). A table that never fills is closed by its opener or expires.
# A filled table can be cancelled by the organizer on a player's request (the cancel_* columns).
class LeagueTable < ApplicationRecord
  STATES = %w[waiting filled closed expired cancelled].freeze
  # What a player writes when asking to cancel or correct a game.
  REASON_MAX = 500
  CANCEL_STATES = %w[pending approved refused].freeze
  # void: the game was cancelled while the request waited, so nobody answered it.
  CORRECTION_STATES = %w[pending corrected kept void].freeze

  belongs_to :league, foreign_key: :event_id, inverse_of: :league_tables
  belongs_to :opener, class_name: "EventParticipant"
  belongs_to :pod, optional: true
  belongs_to :cancel_requested_by, class_name: "EventParticipant", optional: true
  belongs_to :cancel_decided_by, class_name: "User", optional: true
  belongs_to :correction_requested_by, class_name: "EventParticipant", optional: true
  belongs_to :correction_decided_by, class_name: "User", optional: true
  has_many :seats, -> { order(:created_at) },
           class_name: "LeagueTableSeat", dependent: :destroy, inverse_of: :league_table
  has_many :participants, through: :seats, source: :event_participant

  validates :state, inclusion: { in: STATES }

  # Its message in the league's Discord channel follows every change (Discord::SyncTableJob checks the rest).
  after_commit(on: %i[create update]) { Discord::SyncTableJob.later(self) }
  # A table that just filled gets its online game on Convoke (Convoke::CreateGameJob checks the rest).
  after_commit(on: :update, if: -> { saved_change_to_state?(to: "filled") }) { Convoke::CreateGameJob.later(self) }
  validates :cancel_state, inclusion: { in: CANCEL_STATES }, allow_nil: true
  validates :correction_state, inclusion: { in: CORRECTION_STATES }, allow_nil: true

  scope :waiting, -> { where(state: "waiting") }
  scope :filled, -> { where(state: "filled") }
  scope :cancel_pending, -> { where(cancel_state: "pending") }
  # Waiting for the staff's answer. A cancelled table has no game left to correct, so it never counts.
  scope :correction_pending, -> { where(correction_state: "pending").where.not(state: "cancelled") }

  STATES.each { |name| define_method(:"#{name}?") { state == name } }

  def expires_at = created_at + League::TABLE_WAIT

  # Still waiting on paper but past its two hours: nobody can join it, even before the job closed it.
  def overdue?(now = Time.current) = waiting? && expires_at <= now

  def cancel_pending? = cancel_state == "pending"

  def correction_pending? = correction_state == "pending" && !cancelled?

  # Filled and still to be settled: no result for every seat yet.
  def in_play? = filled? && pod.present? && !pod.finished?

  # Frees its players for another table.
  def release_seats!
    seats.where(active: true).update_all(active: false, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end
end
