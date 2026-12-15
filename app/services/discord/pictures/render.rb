# frozen_string_literal: true

require "vips"

module Discord
  module Pictures
    # SVG to PNG through libvips (librsvg draws the text with the Sora and Manrope files the image installs), and the
    # pictures an SVG holds, shrunk and inlined as data: addresses so the drawing never fetches anything itself.
    module Render
      WIDTH = 1040
      LOGO = Rails.public_path.join("icon.png").to_s

      # Our own SVG only. Active Storage blocks libvips's unfuzzed loaders, SVG among them, for uploads (which load
      # from files); only the in-memory SVG loader is let through, and only this module calls it, with drawings
      # made here. Every picture an SVG holds was checked by data_uri first.
      def self.png(svg)
        Vips.block("VipsForeignLoadSvgBuffer", false)
        Vips::Image.svgload_buffer(svg.lstrip).pngsave_buffer(compression: 6)
      end

      # A JPEG data: address of the picture, at most width × height (cropped to fill); nil when it cannot be read.
      def self.data_uri(bytes, width, height)
        return unless raster?(bytes)

        image = Vips::Image.thumbnail_buffer(bytes, width, height: height, crop: :attention)
        "data:image/jpeg;base64,#{Base64.strict_encode64(image.jpegsave_buffer(Q: 82, strip: true))}"
      rescue Vips::Error => e
        Rails.logger.warn("Picture not read (#{e.message.lines.first&.strip})")
        nil
      end

      # JPEG, PNG or WebP by their first bytes: nothing else is opened (never an SVG from outside).
      def self.raster?(bytes)
        head = bytes.to_s.b.byteslice(0, 12).to_s
        head.start_with?("\xFF\xD8\xFF".b, "\x89PNG".b) || (head.start_with?("RIFF") && head.byteslice(8, 4) == "WEBP")
      end

      def self.logo
        @logo ||= "data:image/png;base64,#{Base64.strict_encode64(Vips::Image.thumbnail(LOGO, 112).pngsave_buffer)}"
      end

      # "Rui Manuel" cut to max characters with an ellipsis (SVG text does not wrap or cut by itself).
      def self.fit(text, max)
        text = text.to_s.squish
        text.length > max ? "#{text[0, max - 1].rstrip}…" : text
      end

      def self.svg(template, **locals)
        ApplicationController.render(template: "discord/pictures/#{template}", formats: [:svg], layout: false,
                                     locals: locals)
      end
    end
  end
end
