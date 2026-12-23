# frozen_string_literal: true

# The page's viewport. Safari on an iPhone zooms in when a field with text under 16 px is tapped; maximum-scale=1 stops
# that zoom there, so fields keep their own size (two fingers are stopped in application.css, touch-action on html).
# Other browsers would take maximum-scale=1 as "no pinch zoom", so only an iPhone gets it.
module ViewportHelper
  IPHONE = /\b(iPhone|iPod)\b/

  def viewport_meta
    content = "width=device-width,initial-scale=1"
    content += ",maximum-scale=1" if request.user_agent.to_s.match?(IPHONE)
    tag.meta(name: "viewport", content: content)
  end

  # The icon a phone puts on its home screen. The file is served with a one-year cache, so its address carries a
  # version taken from the picture: a new picture is a new address (owner, 2026-12-11: an iPhone kept the old logo).
  # With phone notices on, the manifest too: an iPhone gives them only to a site put on the Home Screen. Not on the
  # big-screen pages (app: false): with it their icon would open the home page instead of the clock.
  def home_screen_icon_link(app: true)
    icon = tag.link(rel: "apple-touch-icon", href: "/apple-touch-icon.png?v=#{HOME_SCREEN_ICON_VERSION}")
    return icon unless app && Push.configured?

    icon + tag.link(rel: "manifest", href: web_manifest_path, crossorigin: "use-credentials")
  end

  HOME_SCREEN_ICON_VERSION = Digest::SHA256.file(Rails.public_path.join("apple-touch-icon.png")).hexdigest.first(8)
end
