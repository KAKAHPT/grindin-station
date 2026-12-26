# frozen_string_literal: true

# A key of the API (owner, 2026-12-26): who reads Grindin Station's public data from their own site, until when and how
# much. Site admins make them (Admin → API); one given to an organizer (event_organizer, one row each) is made by that
# organizer, on Organizer mode → API, and has no digest until then. Only the SHA-256 digest is kept: the key itself is
# shown once, and one taken away never comes back.
class ApiKey < ApplicationRecord
  PREFIX = "gs_"
  TOKEN = /\A#{PREFIX}[A-Za-z0-9]{32}\z/
  NAME_MAX = 80
  SITE_MAX = 200
  NO_KEY = { digest: nil, last4: nil, made_at: nil, last_used_on: nil }.freeze

  belongs_to :event_organizer, optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :uses, class_name: "ApiKeyUse", dependent: :delete_all

  normalizes :name, with: ->(name) { name.squish }
  normalizes :site, with: ->(site) { tidy_site(site) }

  validates :name, presence: true, length: { maximum: NAME_MAX }
  validates :site, length: { maximum: SITE_MAX }
  validate { errors.add(:site, :web_address) unless site.nil? || self.class.site?(site) }

  scope :in_use, -> { where(revoked_at: nil) }

  # "shop.example" as people type it is https://shop.example.
  def self.tidy_site(site)
    site = site.to_s.squish
    return site.presence if site.empty? || site.include?("://")

    "https://#{site}"
  end

  def self.site?(site)
    uri = URI.parse(site)
    uri.is_a?(URI::HTTP) && uri.host.to_s.include?(".")
  rescue URI::Error
    false
  end

  def self.digest(token) = OpenSSL::Digest::SHA256.hexdigest(token)

  # The key this token opens, or nil: unknown, taken away, past its last day, or of an organizer without access (or
  # whose person is blocked or gone).
  def self.for(token)
    return unless token.is_a?(String) && token.match?(TOKEN)

    key = in_use.find_by(digest: digest(token))
    key if key && !key.ended? && key.owner_well?
  end

  # An organizer may have a key and makes it on their page. Nil: they have one that works.
  def self.give!(organizer, by:, site: nil, ends_on: nil)
    key =
      create_or_find_by!(event_organizer: organizer) do |row|
        row.assign_attributes(name: organizer.name.first(NAME_MAX), revoked_at: Time.current)
      end
    key.with_lock do
      next if key.usable?

      key.start_over(name: organizer.name.first(NAME_MAX), site: site, ends_on: ends_on, created_by: by,
                     revoked_at: nil)
      key
    end
  end

  # { key id => uses in the last seven days }.
  def self.uses_in_a_week(keys)
    ApiKeyUse.where(api_key: keys, day: 6.days.ago.to_date..).group(:api_key_id).sum(:count)
  end

  # A new key, the only time it is seen; the earlier one stops at once. Nil: it was taken away meanwhile.
  def make!
    with_lock do
      next unless usable?

      token = PREFIX + SecureRandom.alphanumeric(32)
      start_over(digest: self.class.digest(token), last4: token.last(4), made_at: Time.current)
      token
    end
  end

  def take! = with_lock { start_over(revoked_at: Time.current) }

  # Another key, or none, in the same row: nothing of the earlier one stays, its uses neither.
  def start_over(**attributes)
    uses.delete_all
    update!(**NO_KEY, **attributes)
  end

  def made? = digest.present?
  def ended? = ends_on.present? && ends_on.past?
  def usable? = revoked_at.nil? && !ended?

  def owner_well?
    return true if event_organizer.nil?

    event_organizer.reachable? && !event_organizer.user.blocked?
  end

  def used!
    update_columns(last_used_on: Time.zone.today) if last_used_on != Time.zone.today # rubocop:disable Rails/SkipsModelValidations
    ApiKeyUse.upsert({ api_key_id: id, day: Time.zone.today, count: 1 }, # rubocop:disable Rails/SkipsModelValidations
                     unique_by: %i[api_key_id day], on_duplicate: Arel.sql("count = api_key_uses.count + 1"))
  end
end
