# frozen_string_literal: true

# The banner the site draws for an event without a cover (owner 2026-11-29) and for a circuit without a banner
# (owner 2026-12-07): a leaning, out-of-focus mosaic of card arts picked from the slug (the id for a circuit). Only
# the picture: the name is written beside or under it wherever it shows (owner 2026-12-17; it was in the logo's tiles).
module AutoBannerHelper
  ARTS = 12

  def auto_banner(event)
    tag.div(tag.div(safe_join(banner_arts(event)), class: "lp-evr-auto-art"),
            class: "lp-evr-auto", "aria-hidden": true, data: { auto_banner: true })
  end

  # The art behind a Featured box: the event's cover, or, without one, the automatic banner.
  def featured_art(event, klass)
    options = { class: klass, data: { feat_art: true }, "aria-hidden": true }
    return tag.span(auto_banner(event), **options) unless event.cover.attached?

    tag.span(**options, style: "background-image: url('#{ticket_banner(event)}')")
  end

  private

  def banner_arts(event)
    first = Zlib.crc32(event.try(:slug) || event.id.to_s)
    Array.new(ARTS) do |index|
      image_tag("landing/c#{((first + index) % 48) + 1}.jpg", alt: "", width: 240, height: 175, decoding: "async")
    end
  end
end
