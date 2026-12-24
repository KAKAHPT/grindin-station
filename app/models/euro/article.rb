# frozen_string_literal: true

module Euro
  # A piece of news on the championship's public page (/euro/news/:slug). Plain text, a paragraph per blank line;
  # only a published one is public. Its address is made from the first title and never changes afterwards.
  # A TO's article goes draft → pending (sent for approval) → published by a site admin, or back to draft
  # (owner, 2026-12-11); a site admin publishes their own at once.
  class Article < ApplicationRecord
    include PictureLimits

    self.table_name = "euro_articles"

    STATES = %w[draft pending published].freeze
    LIMITS = { title: 120, body: 20_000 }.freeze

    belongs_to :author, class_name: "User", optional: true
    has_one_attached :cover do |attachable|
      attachable.variant :wide, resize_to_fill: [1200, 500]
      attachable.variant :card, resize_to_fill: [480, 270]
    end

    enum :state, STATES.index_by(&:itself)

    before_validation :set_slug, on: :create
    validates :title, :body, presence: true
    LIMITS.each { |field, limit| validates field, length: { maximum: limit } }
    validates :slug, presence: true, uniqueness: true
    validate :cover_type_and_size
    limits_pixels_of :cover

    scope :latest, -> { published.order(published_at: :desc, id: :asc) }
    scope :waiting, -> { pending.order(:submitted_at, :id) }

    def publish! = update!(state: "published", published_at: published_at || Time.current)
    def unpublish! = update!(state: "draft")
    def submit! = update!(state: "pending", submitted_at: Time.current)

    # The first lines of the text, for lists and search engines.
    def summary(length = 180) = body.to_s.squish.truncate(length)

    private

    # "Lisbon opens the season" -> lisbon-opens-the-season, then -2, -3… when taken; "news" for a title of signs.
    def set_slug
      base = title.to_s.parameterize.first(80).presence || "news"
      taken = self.class.where("slug = ? OR slug LIKE ?", base, "#{self.class.sanitize_sql_like(base)}-%").pluck(:slug)
      self.slug = free_name(base, taken)
    end

    def free_name(base, taken)
      names = [base] + (2..(taken.size + 2)).map { |number| "#{base}-#{number}" }
      names.find { |name| taken.exclude?(name) }
    end

    def cover_type_and_size
      return unless cover.attached?

      errors.add(:cover, :content_type) unless User::AVATAR_TYPES.include?(cover.blob.content_type)
      errors.add(:cover, :too_big) if cover.blob.byte_size > User::BANNER_MAX_SIZE
    end
  end
end
