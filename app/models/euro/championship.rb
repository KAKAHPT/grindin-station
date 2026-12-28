# frozen_string_literal: true

module Euro
  # The one championship: the Final (where, when, how many seats) and what its public page shows.
  class Championship < ApplicationRecord
    include PictureLimits

    MAX_PHOTOS = 9
    # The longest each typed text may be (the form's fields say the same).
    # Only an invite to a Discord server is ever linked from the public page.
    DISCORD = %r{\Ahttps://(discord\.gg|discord\.com/invite)/[A-Za-z0-9-]{2,40}\z}
    LIMITS = { name: 80, season: 20, city: 60, venue: 80, address: 200, about: 5000, how_to_qualify: 5000 }.freeze
    SCHEDULE_LIMIT = 20_000

    has_one_attached :logo do |attachable|
      attachable.variant :thumb, resize_to_limit: [96, 96]
      attachable.variant :hero, resize_to_limit: [360, 360]
    end
    has_one_attached :banner do |attachable|
      attachable.variant :wide, resize_to_fill: [1600, 500]
    end
    # Pictures of past editions, shown faintly behind the public page.
    has_many_attached :photos do |attachable|
      attachable.variant :frame, resize_to_fill: [800, 533]
    end

    before_validation :tidy_schedule

    validates :name, presence: true
    validates :seats, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :country, format: { with: /\A[A-Z]{2}\z/ }, allow_blank: true
    validates :latitude, numericality: { in: -90..90 }, allow_nil: true
    validates :longitude, numericality: { in: -180..180 }, allow_nil: true
    LIMITS.each { |field, limit| validates field, length: { maximum: limit } }
    normalizes :discord_url, with: ->(url) { WebAddress.discord(url) }
    validates :discord_url, format: { with: DISCORD }, allow_blank: true
    validate :ends_after_start
    validate :seats_cover_the_pools, if: :seats_changed?
    validate :coordinates_together
    validate :schedule_days_dated
    validate :pictures_type_and_size
    limits_pixels_of :logo, :banner, :photos

    # There is one; the first call creates it empty.
    def self.current
      first || create_the_one
    end

    # Two first visits at the same moment must not make two: the second waits and finds the first's.
    def self.create_the_one
      transaction do
        connection.execute("SELECT pg_advisory_xact_lock(hashtext('euro_championship'))")
        first || create!(name: "cEDH European Championship")
      end
    end
    private_class_method :create_the_one

    private

    # The seats can never be fewer than the tickets already given to the countries.
    def seats_cover_the_pools
      pooled = CountryPool.sum(:tickets)
      errors.add(:seats, :below_pools, count: pooled) if seats.to_i < pooled
    end

    def ends_after_start
      errors.add(:ends_on, :before_start) if starts_on && ends_on && ends_on < starts_on
    end

    # The map needs both numbers: one alone would never show it, without a word to the organizer.
    def coordinates_together
      errors.add(latitude ? :longitude : :latitude, :both_needed) if latitude.nil? != longitude.nil?
    end

    # A day with words but no (real) date is refused, never dropped: the organizer's text stays on the form.
    def schedule_days_dated
      errors.add(:schedule, :day_missing) unless schedule.all? { |day| iso_date?(day["day"]) }
      errors.add(:schedule, :too_big) if schedule.to_json.size > SCHEDULE_LIMIT
    end

    def iso_date?(text)
      Date.iso8601(text.to_s).present?
    rescue Date::Error
      false
    end

    # Wholly empty days and empty lines are dropped; everything is plain text.
    def tidy_schedule
      days = Array(schedule).filter_map { |day| tidy_day(day.to_h.stringify_keys) }
      self.schedule = days.sort_by { |day| day["day"] }
    end

    def tidy_day(day)
      tidy = { "day" => day["day"].to_s.strip, "title" => day["title"].to_s.strip,
               "lines" => Array(day["lines"]).flat_map { |line| line.to_s.split(/\r?\n/) }.map(&:strip).compact_blank }
      tidy unless tidy.values.all?(&:blank?)
    end

    def pictures_type_and_size
      picture(:logo, logo.blob, User::AVATAR_MAX_SIZE) if logo.attached?
      picture(:banner, banner.blob, User::BANNER_MAX_SIZE) if banner.attached?
      photos_type_and_size
    end

    def photos_type_and_size
      photos.each { |photo| picture(:photos, photo.blob, User::BANNER_MAX_SIZE) }
      errors.add(:photos, :too_many, count: MAX_PHOTOS) if photos.size > MAX_PHOTOS
    end

    def picture(name, blob, limit)
      errors.add(name, :content_type) unless User::AVATAR_TYPES.include?(blob.content_type)
      errors.add(name, :too_big) if blob.byte_size > limit
    end
  end
end
