# frozen_string_literal: true

# The share buttons (2026-12-11: they open the share dialog with a QR code, shared/_share_dialog).
module ShareHelper
  SHARE_ICON = "M12 3v12M7.5 7.5 12 3l4.5 4.5M8 10.5H6.5A1.5 1.5 0 0 0 5 12v7.5A1.5 1.5 0 0 0 6.5 21h11a1.5 " \
               "1.5 0 0 0 1.5-1.5V12a1.5 1.5 0 0 0-1.5-1.5H16"

  # A round button on an event (tickets and the event header) with the event's full link.
  def share_button(event, extra_class = nil)
    share_control(share_icon, url: request.base_url + ticket_href(event), title: event.name,
                              label: t("share.button"), html_class: ["share-btn", extra_class])
  end

  # The same button with its word, beside Save at the foot of the registration card (shared/_save_share).
  def share_word_button(event)
    share_control(safe_join([share_icon, tag.span(t("share.button"))]), url: request.base_url + ticket_href(event),
                                                                        title: event.name, label: t("share.button"),
                                                                        html_class: "share-word")
  end

  # Share table on My table: a QR of the page where that table is (2026-12-11). path: a path on this site,
  # made a full link in the browser (the table is also drawn by live broadcasts, outside any request).
  def table_share_button(path, title)
    tag.div(share_control(safe_join([share_icon, tag.span(t("share.table"))]), url: path,
                                                                               title: title, label: t("share.table"),
                                                                               html_class: "table-share"),
            class: "mt-3 flex justify-center", data: { table_share: true })
  end

  private

  def share_control(content, url:, title:, label:, html_class:)
    tag.button(content, type: "button", class: html_class, title: label, "aria-label": label,
                        data: { controller: "share", action: "share#open", share_button: true, share_url_value: url,
                                share_title_value: title, share_copied_value: t("share.copied") })
  end

  def share_icon
    tag.svg(tag.path(d: SHARE_ICON), viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 1.8,
                                     "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": "true")
  end
end
