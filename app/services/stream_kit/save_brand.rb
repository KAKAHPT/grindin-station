# frozen_string_literal: true

module StreamKit
  # Saves what an organizer changed of the look, for all events (event nil) or for one. An event's row keeps only what
  # is different from all events, so a change made later for all of them still reaches it.
  class SaveBrand
    PICTURES = %w[logo background].freeze
    FIELDS = %w[name colour link starting_text break_text end_text language].freeze
    # What the dock and the settings page may send.
    PERMITTED = [*FIELDS, *Brand::SWITCHES, *PICTURES].map(&:to_sym).freeze

    # In the dock, "all my events" said while looking at one means that one too: what it had of its own gives way.
    def self.everywhere(kit:, attributes:, event: nil)
      row = call(kit: kit, attributes: attributes)
      own = kit.brands.find_by(event: event) if event && row.errors.none?
      return row unless own

      names = attributes.to_h.stringify_keys.keys
      names.include?("logo") && own.logo.purge_later
      own.update!((names - PICTURES).index_with(nil))
      kit.changed!
      row
    end

    # remove: the pictures to take away. @return [StreamKit::Brand], with its errors when it was refused
    def self.call(kit:, attributes:, event: nil, remove: []) # rubocop:disable Metrics/AbcSize
      main = kit.main_brand
      row = event ? kit.brands.find_or_initialize_by(event: event) : main
      values = attributes.to_h.stringify_keys
      values = only_different(values, Look.new(kit)) if event
      return row unless row.update(values)

      (PICTURES & remove.map(&:to_s)).each { |name| row.public_send(name).purge_later }
      kit.update!(version: kit.version + 1)
      kit.announce
      row
    end

    def self.only_different(values, general)
      values.to_h do |name, value|
        same =
          if name.start_with?("show_") then general.show?(name.delete_prefix("show_")) == ActiveModel::Type::Boolean.new.cast(value)
          elsif name.in?(FIELDS) then value.to_s.squish.casecmp?(general.public_send(name).to_s)
          end
        [name, same ? nil : value]
      end
    end
    private_class_method :only_different
  end
end
