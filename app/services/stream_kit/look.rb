# frozen_string_literal: true

module StreamKit
  # The organizer's look for one event: what the event's own row says, else what the organizer chose for all events,
  # else the kit's defaults. Read by the overlay, the dock and the settings page.
  class Look
    COLOUR = "#eef0f2"
    # The plates and boxes it is written on.
    GROUND = "#111315"

    attr_reader :kit, :event

    def initialize(kit, event = nil)
      @kit = kit
      @event = event
      rows = kit.brands.with_attached_logo.with_attached_background.where(event_id: [nil,
                                                                                     event&.id]).index_by(&:event_id)
      @rows = [(rows[event.id] if event), rows[nil]].compact
    end

    def name = pick(:name) || event&.name || kit.name
    def colour = pick(:colour) || COLOUR
    def link = pick(:link)
    def language = pick(:language) || "en"
    def starting_text = pick(:starting_text) || word("starting_text")
    def break_text = pick(:break_text) || word("break_text")
    def end_text = pick(:end_text) || word("end_text")

    # Everything shows until it is switched off.
    def show?(what)
      value = @rows.lazy.filter_map { |row| [row["show_#{what}"]] unless row["show_#{what}"].nil? }.first
      value.nil? || value.first
    end

    # The kit's own logo, else the organizer's picture on the site.
    def logo
      attached(:logo)&.variant(:screen) || site_logo&.variant(:profile)
    end

    def background = attached(:background)&.variant(:screen)

    # Bars and seat numbers must be seen on the dark screens: 3 to 1 at least (WCAG, large text).
    def readable? = contrast(GROUND) >= 3

    private

    def word(key) = I18n.t("stream_kit.live.#{key}", locale: language)

    def pick(field) = @rows.lazy.filter_map { |row| row[field].presence }.first

    def attached(name)
      @rows.lazy.map { |row| row.public_send(name) }.find(&:attached?)
    end

    def site_logo
      picture = kit.event_organizer.picture
      picture if picture&.attached?
    end

    def contrast(other)
      light, dark = [luminance(colour), luminance(other)].sort.reverse
      (light + 0.05) / (dark + 0.05)
    end

    def luminance(hex)
      red, green, blue =
        hex.delete("#").scan(/../).map do |pair|
          part = pair.hex / 255.0
          part <= 0.03928 ? part / 12.92 : ((part + 0.055) / 1.055)**2.4
        end
      (0.2126 * red) + (0.7152 * green) + (0.0722 * blue)
    end
  end
end
