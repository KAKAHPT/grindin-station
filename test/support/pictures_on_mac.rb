# frozen_string_literal: true

require "open3"

# On macOS, librsvg draws text through CoreText, which aborts or hangs inside a forked process ("multi-threaded
# process forked"), and parallel tests run in forked workers. There the tests turn the SVG into a PNG through the
# vips command in a fresh process instead; the SVG itself is still drawn by the app. Linux (CI, the server's
# image) runs Discord::Pictures::Render.png as it is.
if RUBY_PLATFORM.include?("darwin") && system("command -v vips > /dev/null 2>&1")
  module PicturesOnMac
    def png(svg)
      Dir.mktmpdir("pictures") do |dir|
        source = File.join(dir, "picture.svg")
        target = File.join(dir, "picture.png")
        File.write(source, svg.lstrip)
        _out, error, status = Open3.capture3("vips", "copy", source, target)
        raise Vips::Error, error unless status.success?

        File.binread(target)
      end
    end
  end

  Discord::Pictures::Render.singleton_class.prepend(PicturesOnMac)
end
