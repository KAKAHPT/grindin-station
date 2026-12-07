# frozen_string_literal: true

# The page's viewport. Safari on an iPhone zooms in when a field with text under 16 px is tapped; maximum-scale=1 stops
# that zoom there (an iPhone still lets the reader pinch to zoom), so fields keep their own size. Other browsers would
# take maximum-scale=1 as "no pinch zoom", so only an iPhone gets it.
module ViewportHelper
  IPHONE = /\b(iPhone|iPod)\b/

  def viewport_meta
    content = "width=device-width,initial-scale=1"
    content += ",maximum-scale=1" if request.user_agent.to_s.match?(IPHONE)
    tag.meta(name: "viewport", content: content)
  end
end
