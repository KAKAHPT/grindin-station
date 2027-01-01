# frozen_string_literal: true

# What the public pages of an organizer (/o/:handle) and of a team (/teams/:slug) have in common: a logo, a banner and
# the links to where else they are.
module PublicPage
  extend ActiveSupport::Concern

  # The links, in display order; each is a full http(s) URL or blank.
  LINKS = %w[website instagram discord youtube twitch x].freeze
  LINK_LABELS = { "website" => "Website", "instagram" => "Instagram", "discord" => "Discord", "youtube" => "YouTube",
                  "twitch" => "Twitch", "x" => "X" }.freeze
  # The sprite icon shown for each link (app/assets/images/icons.svg).
  LINK_ICONS = { "website" => "globe", "instagram" => "instagram", "discord" => "discord", "youtube" => "youtube",
                 "twitch" => "twitch", "x" => "x-logo" }.freeze

  included do
    include PictureLimits

    # Same types and sizes as the account's pictures.
    has_one_attached :logo do |attachable|
      attachable.variant :thumb, resize_to_fill: [96, 96]
      attachable.variant :profile, resize_to_fill: [256, 256]
    end
    has_one_attached :banner do |attachable|
      attachable.variant :card, resize_to_fill: [800, 300]
      attachable.variant :wide, resize_to_fill: [1600, 400]
      # The top of the page, up to a large screen (the person's own banner has a :cover too).
      attachable.variant :cover, resize_to_limit: [2400, 1400]
    end

    validate :images_type_and_size
    limits_pixels_of :logo, :banner

    normalizes :links, with: ->(links) { PublicPage.tidy_links(links) }
    validate :links_are_urls
  end

  def self.tidy_links(links)
    # "joao.silva" is a name on Instagram, not a site: a network's link needs more than a word with a dot.
    links.to_h.slice(*LINKS).to_h do |key, url|
      site = key == "website" || url.to_s.match?(%r{/|\A\s*www\.}i)
      [key, site ? WebAddress.tidy(url) : url.to_s.strip]
    end.compact_blank
  end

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
