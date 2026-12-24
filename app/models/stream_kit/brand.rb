# frozen_string_literal: true

module StreamKit
  # What an organizer may change of the look: the logo, a name, a colour, a link, a few texts and what appears. The row
  # without an event is for all of them; an event's row holds only what that event changes (blank: as all of them).
  # Read both together with StreamKit::Look.
  class Brand < ApplicationRecord
    include PictureLimits

    # PNG and WebP keep a transparent background; no SVG (it can carry a script).
    LOGO_TYPES = %w[image/png image/webp image/jpeg].freeze
    LOGO_MAX = 4.megabytes
    BACKGROUND_MAX = 6.megabytes
    LIMITS = { name: 80, link: 60, starting_text: 40, break_text: 40, end_text: 40 }.freeze
    SWITCHES = %i[show_commanders show_flags show_photos show_standing].freeze

    belongs_to :kit, class_name: "StreamKit::Kit"
    belongs_to :event, optional: true
    # Never cropped, never larger than the screens need.
    has_one_attached(:logo) { |file| file.variant :screen, resize_to_limit: [900, 900], format: :png }
    has_one_attached(:background) { |file| file.variant :screen, resize_to_fill: [1920, 1080], format: :jpg }

    normalizes(*LIMITS.keys, with: ->(text) { text.squish.presence })
    normalizes :colour, with: ->(code) { code.strip.downcase.sub(/\A(?=\h{6}\z)/, "#").presence }
    normalizes :language, with: ->(code) { code.presence }

    LIMITS.each { |field, max| validates field, length: { maximum: max } }
    validates :colour, format: { with: /\A#\h{6}\z/ }, allow_nil: true
    validates :language, inclusion: { in: StreamKit::LANGUAGES }, allow_nil: true
    validates :event_id, uniqueness: { scope: :kit_id }
    validate :pictures_type_and_size
    limits_pixels_of :logo, :background

    private

    def pictures_type_and_size
      { logo: LOGO_MAX, background: BACKGROUND_MAX }.each do |field, max|
        blob = attachment_changes[field.to_s].try(:blob) or next
        errors.add(field, :content_type) unless LOGO_TYPES.include?(blob.content_type)
        errors.add(field, :too_big) if blob.byte_size > max
      end
    end
  end
end
