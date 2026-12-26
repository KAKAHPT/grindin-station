# frozen_string_literal: true

# Admin → Notices.
module AnnouncementsHelper
  # What the button says and asks for each audience and place: { "players" => { top:, bell:, ask: }, … }. A strip can
  # be taken down, so only the bell asks first.
  def announcement_buttons
    Announcement::AUDIENCES.index_with do |audience|
      count = Announcement.recipients(audience).count
      { top: t("admin.announcements.show"), bell: t("admin.announcements.send.#{audience}", count: count),
        ask: t("admin.announcements.ask.#{audience}", count: count) }
    end
  end

  # "Top of the site · Notice · Everyone · 26 Dec, 21:30 to 26 Dec, 23:30".
  def announcement_facts(notice)
    return announcement_bell_facts(notice) unless notice.top?

    [t("admin.announcements.places.top"), t("admin.announcements.kinds.#{notice.kind}"),
     t("admin.announcements.audiences.#{notice.audience}"), announcement_hours(notice)].join(" · ")
  end

  private

  def announcement_hours(notice)
    ends = [notice.taken_down_at, notice.ends_at].compact.min
    return t("admin.announcements.never_shown") if ends < notice.starts_at

    t("admin.announcements.from_to", from: l(notice.starts_at, format: :short), to: l(ends, format: :short))
  end

  def announcement_bell_facts(notice)
    [t("admin.announcements.places.bell"),
     t("admin.announcements.reached.#{notice.audience}", count: notice.recipients_count.to_i),
     l(notice.created_at, format: :short)].join(" · ")
  end
end
