# frozen_string_literal: true

# Where the banner sits on the top of the profile (owner, 2026-12-27), as the person left it in Adjust banner: the
# picture's ratio (width by height) and, for each screen that was set, a point and a zoom. "wide" is every screen from
# 640 px up, "phone" the ones under it. y (0 to 1) is the point of the picture that sits on a line just above the name,
# so words left above the name stay there on every width; x is the share of what hangs over the sides. The CSS does the
# sums (pp-crop in application.css). Kept in users.banner_position with the picture's key, so a place never passes on to
# another picture.
class BannerPosition
  VIEWS = %w[wide phone].freeze
  LIMITS = { "x" => 0.0..1.0, "y" => 0.0..1.0, "zoom" => 1.0..3.0 }.freeze
  RATIO = 0.1..10.0
  MAX_LENGTH = 500

  class << self
    # The place in what the browser sent (JSON), its numbers within their limits; nil when it is not one.
    def read(json)
      sent = parse(json) or return

      ratio = number(sent["ratio"], RATIO)
      views = VIEWS.index_with { |view| point(sent[view]) }.compact
      { "ratio" => ratio, **views } if ratio && views.any?
    end

    private

    def parse(json)
      return if json.blank? || json.length > MAX_LENGTH

      JSON.parse(json).then { |sent| sent if sent.is_a?(Hash) }
    rescue JSON::ParserError
      nil
    end

    def point(sent)
      return unless sent.is_a?(Hash)

      at = LIMITS.to_h { |name, limits| [name, number(sent[name], limits)] }
      at if at.values.all?
    end

    def number(sent, limits)
      sent.to_f.clamp(limits).round(4) if sent.is_a?(Numeric)
    end
  end

  def initialize(place)
    @place = place
  end

  def set?(view) = @place.key?(view)

  # The place as the page's custom properties: numbers only, checked when they came in.
  def style
    points =
      VIEWS.flat_map do |view|
        @place.fetch(view, {}).slice(*LIMITS.keys).map { |name, value| "--#{view}-#{name}:#{plain(value)}" }
      end
    ["--ratio:#{plain(@place['ratio'])}", *points].join(";")
  end

  def as_json(*) = @place.except("key")

  private

  def plain(value) = value.to_f.to_s.delete_suffix(".0")
end
