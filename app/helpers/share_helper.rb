# frozen_string_literal: true

# The share button of an event (tickets and the event header; owner, 2026-12-05).
module ShareHelper
  SHARE_ICON = "M12 3v12M7.5 7.5 12 3l4.5 4.5M8 10.5H6.5A1.5 1.5 0 0 0 5 12v7.5A1.5 1.5 0 0 0 6.5 21h11a1.5 " \
               "1.5 0 0 0 1.5-1.5V12a1.5 1.5 0 0 0-1.5-1.5H16"

  # A round button: the phone's share sheet with the event's full link (share_controller), or the link copied.
  def share_button(event, extra_class = nil)
    label = t("share.button")
    svg = tag.svg(tag.path(d: SHARE_ICON), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
                                           "stroke-width": 1.8, "stroke-linecap": "round", "stroke-linejoin": "round",
                                           "aria-hidden": "true")
    tag.button(svg, type: "button", class: ["share-btn", extra_class], title: label, "aria-label": label,
                    data: { controller: "share", action: "share#open", share_button: true,
                            share_url_value: request.base_url + ticket_href(event), share_title_value: event.name,
                            share_copied_value: t("share.copied") })
  end
end
