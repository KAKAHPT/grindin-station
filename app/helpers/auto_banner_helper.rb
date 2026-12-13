# frozen_string_literal: true

# The banner the site draws for an event without a cover (owner 2026-11-29) and for a circuit without a banner
# (owner 2026-12-07): a leaning, out-of-focus mosaic of card arts picked from the slug (the id for a circuit), with
# the name in the logo's tiles (.lp-evr-auto). flaps: false leaves the name out (the circuit page has its own box).
module AutoBannerHelper
  # The name in tiles: at most LINE letters a line and LINES lines.
  LINE = 12
  LINES = 3
  ARTS = 12

  def auto_banner(event, flaps: true)
    parts = [tag.div(safe_join(banner_arts(event)), class: "lp-evr-auto-art"), (banner_flaps(event.name) if flaps)]
    tag.div(safe_join(parts.compact), class: "lp-evr-auto", "aria-hidden": true, data: { auto_banner: true })
  end

  # The art behind a Featured box: the event's cover, or, without one, the automatic banner without the name.
  def featured_art(event, klass)
    options = { class: klass, data: { feat_art: true }, "aria-hidden": true }
    return tag.span(auto_banner(event, flaps: false), **options) unless event.cover.attached?

    tag.span(**options, style: "background-image: url('#{ticket_banner(event)}')")
  end

  # The name in capitals wrapped at LINE letters; a longer word and whatever is past the last line end in "…".
  def banner_lines(name)
    lines = banner_wrap(name.upcase.split.map { |word| banner_cut(word) })
    return lines if lines.size <= LINES

    lines.first(LINES).tap { |kept| kept[-1] = "#{kept.last.first(LINE - 1)}…" }
  end

  private

  def banner_flaps(name)
    lines = banner_lines(name)
    tag.div(safe_join(lines.map { |line| banner_line(line) }), class: "lp-evr-flaps",
                                                               style: "--n: #{lines.map(&:length).max}")
  end

  # Words joined into lines while they fit.
  def banner_wrap(words)
    words.each_with_object([]) do |word, lines|
      joins = lines.any? && lines.last.length + word.length < LINE
      joins ? lines[-1] = "#{lines.last} #{word}" : lines << word
    end
  end

  def banner_cut(text) = text.length > LINE ? "#{text.first(LINE - 1)}…" : text

  def banner_line(line)
    tag.div(safe_join(line.chars.map { |letter| letter == " " ? tag.i(class: "sp") : tag.i(letter) }), class: "line")
  end

  def banner_arts(event)
    first = Zlib.crc32(event.try(:slug) || event.id.to_s)
    Array.new(ARTS) do |index|
      image_tag("landing/c#{((first + index) % 48) + 1}.jpg", alt: "", width: 240, height: 175, decoding: "async")
    end
  end
end
