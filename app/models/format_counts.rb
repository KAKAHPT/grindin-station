# frozen_string_literal: true

# Which multiplayer formats count for the metagame and which have leaderboards (Admin → Formats, site_settings
# `counts.<list>.<play>`): cEDH always, the others once an admin says so. Every format is rated on its own
# (Event#play) whether its leaderboards show or not, so none touches another's and one switched on is complete.
module FormatCounts
  LISTS = %i[metagame leaderboards].freeze
  CEDH = "multiplayer"
  OTHERS = (Event::POD_PLAYS - [CEDH]).freeze

  class << self
    # An unknown list raises, so a typo cannot read as "off".
    def plays(list) = [CEDH, *OTHERS.select { |play| on?(list, play) }]

    def on?(list, play)
      known!(list)
      play == CEDH || (play.in?(OTHERS) && switches.fetch(setting(list, play), false))
    end

    # Applies from this request on.
    def set!(list, play, on)
      known!(list)
      raise ArgumentError, "unknown format #{play}" unless play.in?(OTHERS)

      SiteSetting.set(setting(list, play), on ? "true" : "false")
      Current.format_counts = nil
    end

    private

    def known!(list)
      raise ArgumentError, "unknown list #{list}" unless list.in?(LISTS)
    end

    def setting(list, play) = "counts.#{list}.#{play}"

    # Read once per request.
    def switches
      Current.format_counts ||=
        SiteSetting.where(key: LISTS.product(OTHERS).map { |list, play| setting(list, play) }).pluck(:key, :value)
          .to_h.transform_values { |value| value == "true" }
    end
  end
end
