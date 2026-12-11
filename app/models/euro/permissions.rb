# frozen_string_literal: true

module Euro
  # What the championship's staff may do, switched by the site admins on Admin Euro (site_settings `euro.<key>`).
  # A site admin is never limited by these (Euro::Access).
  module Permissions
    DEFAULTS = {
      tos_submit_events: true,
      country_tos_add_regionals: true,
      tos_ask_tickets: true,
      final_to_changes_seats: false,
      final_to_manages_roles: true,
      final_to_publishes_news: true,
      final_to_edits_page: true,
      country_tos_write_news: true
    }.freeze

    class << self
      # An unknown key raises, so a typo cannot read as "off".
      def on?(key)
        default = DEFAULTS.fetch(key.to_sym)
        stored = SiteSetting.get(setting(key))
        stored.nil? ? default : stored == "true"
      end

      def set!(key, on)
        DEFAULTS.fetch(key.to_sym)
        SiteSetting.set(setting(key), on ? "true" : "false")
      end

      def all
        stored = SiteSetting.where(key: DEFAULTS.keys.map { |key| setting(key) }).pluck(:key, :value).to_h
        DEFAULTS.to_h { |key, default| [key, stored.fetch(setting(key), default.to_s) == "true"] }
      end

      private

      def setting(key) = "euro.#{key}"
    end
  end
end
