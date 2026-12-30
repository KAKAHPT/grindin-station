# frozen_string_literal: true

# Which multiplayer formats count for the metagame and which have leaderboards (Admin → Formats, site_settings
# `counts.<list>.<play>`). cEDH always does. Every format is rated on its own (Event#play), so one with leaderboards
# never touches another's.
module FormatCounts
  # What a format other than cEDH does until an admin says otherwise.
  DEFAULTS = { metagame: false, leaderboards: true }.freeze
  LISTS = DEFAULTS.keys.freeze
  CEDH = "multiplayer"
  OTHERS = (Event::POD_PLAYS - [CEDH]).freeze

  class << self
    # An unknown list raises, so a typo cannot read as "off".
    def plays(list) = [CEDH, *OTHERS.select { |play| on?(list, play) }]

    def on?(list, play)
      default = DEFAULTS.fetch(list)
      return play == CEDH unless play.in?(OTHERS)

      switches.fetch(setting(list, play), default)
    end

    # Applies from this request on.
    def set!(list, play, on)
      raise ArgumentError, "unknown format #{play}" unless DEFAULTS.key?(list) && play.in?(OTHERS)

      SiteSetting.set(setting(list, play), on ? "true" : "false")
      Current.format_counts = nil
    end

    private

    def setting(list, play) = "counts.#{list}.#{play}"

    # Read once per request.
    def switches
      Current.format_counts ||=
        SiteSetting.where(key: LISTS.product(OTHERS).map { |list, play| setting(list, play) }).pluck(:key, :value)
          .to_h.transform_values { |value| value == "true" }
    end
  end
end
