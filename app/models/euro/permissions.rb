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
      def on?(key) = all.fetch(key.to_sym)

      # Applies from this request on.
      def set!(key, on)
        DEFAULTS.fetch(key.to_sym)
        SiteSetting.set(setting(key), on ? "true" : "false")
        Current.euro_permissions = nil
      end

      # Every switch, read once per request (a page asks the same one on every line).
      def all
        Current.euro_permissions ||=
          begin
            stored = SiteSetting.where(key: DEFAULTS.keys.map { |key| setting(key) }).pluck(:key, :value).to_h
            DEFAULTS.to_h { |key, default| [key, stored.fetch(setting(key), default.to_s) == "true"] }.freeze
          end
      end

      private

      def setting(key) = "euro.#{key}"
    end
  end
end
