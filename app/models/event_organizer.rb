# frozen_string_literal: true

class EventOrganizer < ApplicationRecord
  # Its own logo and banner; blank falls back to the person's (#picture, #cover). And its links.
  include PublicPage

  belongs_to :user, optional: true

  has_many :events, dependent: :destroy
  # Events of others this organization was asked to organize with them (EventCollaboration).
  has_many :event_collaborations, dependent: :destroy
  has_many :circuits, dependent: :destroy
  has_one :stream_kit, class_name: "StreamKit::Kit", dependent: :destroy
  has_one :api_key, dependent: :destroy
  has_many :community_messages, dependent: :destroy
  # European Championship roles held through this organizer account; a removed role's row outlives it.
  has_many :euro_roles, class_name: "Euro::Role", dependent: :nullify

  NAME_MAX = 80

  normalizes :name, with: ->(name) { name.strip.presence }
  validates :name, length: { maximum: NAME_MAX }

  scope :suspended, -> { where.not(suspended_at: nil) }
  # Kept off the public site by an admin with everything of theirs (Event.shown); they work as always.
  scope :hidden_by_admin, -> { where(hidden_by_admin: true) }
  # Whom a form offers by name to work with: active, on the site, the person still there.
  scope :offered, lambda {
    joins(:user).where(suspended_at: nil, hidden_by_admin: false, users: { anonymized_at: nil, blocked_at: nil })
  }

  # The ids of whoever created one of these events or organizes it with its owner (never a suspended account there).
  def self.ids_of(events)
    events.distinct.pluck(:event_organizer_id) |
      EventCollaboration.accepted.joins(:event_organizer)
        .where(event_id: events.select(:id), event_organizers: { suspended_at: nil, hidden_by_admin: false })
        .distinct.pluck(:event_organizer_id)
  end

  # For the API and the box to paste: whoever has this @, unless suspended or removed.
  def self.at_handle!(handle)
    organizer = User.find_by!(handle: handle).event_organizer
    organizer&.reachable? ? organizer : raise(ActiveRecord::RecordNotFound)
  end

  def reachable? = !suspended? && user.present? && !user.anonymized?

  # The organizer's own name ("Coimbra Cup"), else the person's.
  def name = self[:name] || user&.name

  # The logo, else the person's photo; the banner, else the banner on the person's account.
  def picture = logo.attached? ? logo : user&.avatar
  def cover = banner.attached? ? banner : user&.banner

  # "CC" for "Coimbra Cup".
  def initials = name.to_s.split.first(2).pluck(0).join.upcase

  # Suspended by an admin: the user loses organizer access and the events not yet finished leave the public site.
  def suspended? = suspended_at.present?

  CURRENCIES = {
    euro: 0,
    dollar: 1,
    real: 2
  }.freeze

  enum :default_currency, CURRENCIES

  validates :description, length: { maximum: 2000 }
  validates :location, length: { maximum: 80 }
end
