# frozen_string_literal: true

module StreamKit
  # A sponsor in the bar at the bottom of the screens: its logo, or its name when there is none.
  class Sponsor < ApplicationRecord
    include PictureLimits

    MAX = 6
    NAME_MAX = 40

    belongs_to :kit, class_name: "StreamKit::Kit", inverse_of: :sponsors
    has_one_attached(:logo) { |file| file.variant :bar, resize_to_limit: [480, 120], format: :png }

    normalizes :name, with: ->(name) { name.squish }
    validates :name, presence: true, length: { maximum: NAME_MAX }
    validate(on: :create) do
      errors.add(:base, :too_many, max: MAX) if kit && kit.sponsors.where.not(id: nil).count >= MAX
    end
    validate :logo_type_and_size
    limits_pixels_of :logo

    private

    def logo_type_and_size
      blob = attachment_changes["logo"].try(:blob) or return
      errors.add(:logo, :content_type) unless Brand::LOGO_TYPES.include?(blob.content_type)
      errors.add(:logo, :too_big) if blob.byte_size > Brand::LOGO_MAX
    end
  end
end
