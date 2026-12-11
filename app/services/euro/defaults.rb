# frozen_string_literal: true

module Euro
  # The public page as it comes: logo, banner, photos and texts from db/euro_defaults. Fills only what is still
  # empty, so anything changed in Eurostaff stays; safe to run again.
  module Defaults
    FOLDER = Rails.root.join("db/euro_defaults")
    TYPES = { ".png" => "image/png", ".jpg" => "image/jpeg" }.freeze
    PLACE = %w[latitude longitude].freeze

    def self.apply
      championship = Championship.current
      championship.with_lock do
        fill(championship)
        attach(championship)
      end
      championship
    end

    def self.fill(championship)
      missing = page.select { |field, _| empty?(championship, field) }
      championship.update!(missing) if missing.any?
    end

    # The coordinates count as one: a pair already set is never replaced by half.
    def self.empty?(championship, field)
      return PLACE.all? { |name| championship[name].nil? } if PLACE.include?(field)
      return championship.seats.zero? if field == "seats"

      championship[field].blank?
    end

    def self.attach(championship)
      championship.logo.attach(picture("logo.png")) unless championship.logo.attached?
      championship.banner.attach(picture("banner.jpg")) unless championship.banner.attached?
      championship.photos.attach(photos) unless championship.photos.attached?
    end

    def self.photos = FOLDER.glob("photo-*.jpg").sort.map { |file| picture(file.basename.to_s) }

    def self.picture(name)
      { io: FOLDER.join(name).open, filename: name, content_type: TYPES.fetch(File.extname(name)) }
    end

    def self.page = YAML.safe_load_file(FOLDER.join("page.yml"))
  end
end
