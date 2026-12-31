# frozen_string_literal: true

class EventOrganizer < ApplicationRecord
  include PictureLimits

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

  # The organizer's own picture and banner (Organizer profile editor); blank falls back to the person's (#picture,
  # #cover). Same types and sizes as the account's.
  has_one_attached :logo do |attachable|
    attachable.variant :thumb, resize_to_fill: [96, 96]
    attachable.variant :profile, resize_to_fill: [256, 256]
  end
  has_one_attached :banner do |attachable|
    attachable.variant :card, resize_to_fill: [800, 300]
    attachable.variant :wide, resize_to_fill: [1600, 400]
    # The top of the organizer's page, up to a large screen (the person's own banner has a :cover too).
    attachable.variant :cover, resize_to_limit: [2400, 1400]
  end

  normalizes :name, with: ->(name) { name.strip.presence }
  validates :name, length: { maximum: NAME_MAX }
  validate :images_type_and_size
  limits_pixels_of :logo, :banner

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

  # The About links, in display order; each is a full http(s) URL or blank.
  LINKS = %w[website instagram discord youtube twitch x].freeze
  LINK_LABELS = { "website" => "Website", "instagram" => "Instagram", "discord" => "Discord", "youtube" => "YouTube",
                  "twitch" => "Twitch", "x" => "X" }.freeze
  # The sprite icon shown for each link (app/assets/images/icons.svg).
  LINK_ICONS = { "website" => "globe", "instagram" => "instagram", "discord" => "discord", "youtube" => "youtube",
                 "twitch" => "twitch", "x" => "x-logo" }.freeze

  validates :description, length: { maximum: 2000 }
  validates :location, length: { maximum: 80 }
  validate :links_are_urls
  normalizes :links, with: lambda { |links|
    # "joao.silva" is a name on Instagram, not a site: a network's link needs more than a word with a dot.
    links.to_h.slice(*LINKS).to_h { |key, url|
      site = key == "website" || url.to_s.match?(%r{/|\A\s*www\.}i)
      [key, site ? WebAddress.tidy(url) : url.to_s.strip]
    }.compact_blank
  }

  # [[key, url]] of the links set, in LINKS order.
  def link_list = LINKS.filter_map { |key| [key, links[key]] if links[key].present? }

  private

  def links_are_urls
    links.each do |key, url|
      errors.add(:links, :invalid_url, label: LINK_LABELS.fetch(key, key)) unless http_url?(url)
    end
  end

  def http_url?(url)
    uri = URI.parse(url)
    uri.is_a?(URI::HTTP) && uri.host.present?
  rescue URI::InvalidURIError
    false
  end

  # Only a file just uploaded is checked (those already stored passed this check), so a save reads no blobs.
  def images_type_and_size
    { logo: User::AVATAR_MAX_SIZE, banner: User::BANNER_MAX_SIZE }.each do |field, max|
      blob = attachment_changes[field.to_s].try(:blob)
      next unless blob

      errors.add(field, :content_type) unless User::AVATAR_TYPES.include?(blob.content_type)
      errors.add(field, :too_big) if blob.byte_size > max
    end
  end
end
