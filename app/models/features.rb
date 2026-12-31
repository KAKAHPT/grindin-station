# frozen_string_literal: true

# The modules that can be paused: `Features.on?(:feed)` in views and controllers,
# `constraints(Features.constraint(:feed))` around a module's routes, so its addresses are not found while it is off.
# config/features.yml is the default; a switch set on Admin → Modules (site_settings `module.<name>`) wins over it,
# per site (the real site and staging each have their own database). The switches are read once per request.
module Features
  NAMES = %i[feed leagues circuits rankings teams one_v_one fairness organizers judges euro metagame discord
             road no_internet stream_kit stream_kit_open api community].freeze

  class << self
    # Tests assign a set (Features.launch) and nil to go back to the file.
    attr_writer :settings

    # An unknown name raises, so a typo cannot read as "off".
    def on?(name) = switches.fetch(name) { default?(name) }

    # What the file says, before any switch.
    def default?(name) = settings.fetch(name)

    # Admin → Modules: stores the switch and applies it from this request on.
    def switch!(name, on)
      default?(name)
      SiteSetting.set(key(name), on ? "true" : "false")
      Current.feature_switches = nil
    end

    # Whether an admin ever set its switch: not what it says. Asks nothing more than on? does.
    def switched?(name) = switches.key?(name)

    def settings = @settings || of_the_file(Staging.on? ? "staging" : Rails.env)

    # What production runs with.
    def launch = read("production")

    def constraint(name) = ->(_request) { on?(name) }

    private

    # Kept per environment: what a test reads as the test site never stays for the next one.
    def of_the_file(env) = (@of_the_file ||= {})[env] ||= read(env)

    def read(env) = Rails.application.config_for(:features, env: env).to_h.slice(*NAMES)

    def key(name) = "module.#{name}"

    def switches
      Current.feature_switches ||=
        SiteSetting.where(key: NAMES.map { |name| key(name) }).pluck(:key, :value)
          .to_h { |stored, value| [stored.delete_prefix("module.").to_sym, value == "true"] }
    end
  end
end
