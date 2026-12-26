# frozen_string_literal: true

# The strip at the top of the site (shared/_site_notice), written in Admin → Notices.
module SiteNoticeHelper
  UUID = /\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/

  # The one this reader sees now, or nil. The device remembers the ones closed on it in a cookie
  # (site_notice_controller.js).
  def site_notice
    Announcement.shown_to(current_user, closed: cookies[:closed_notices].to_s.scrub.scan(UUID))
  end
end
