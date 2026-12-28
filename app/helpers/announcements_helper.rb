# frozen_string_literal: true

# Admin → Notices.
module AnnouncementsHelper
  # What the button says and asks for each audience and place: { "players" => { top:, bell:, ask: }, … }, and for one
  # organizer ("organizer", whose name the page puts in place of {name}). A strip can be taken down, so only the bell
  # asks first.
  def announcement_buttons
    one = { top: t("admin.announcements.show"), bell: t("admin.announcements.send.organizers", count: 1),
            ask: t("admin.announcements.ask_one", name: "{name}") }
    Announcement::AUDIENCES.index_with do |audience|
      count = Announcement.recipients(audience).count
      { top: t("admin.announcements.show"), bell: t("admin.announcements.send.#{audience}", count: count),
        ask: t("admin.announcements.ask.#{audience}", count: count) }
    end.merge("organizer" => one)
  end

  # "Coimbra Cup · @coimbra", by name: the organizers with access.
  def announcement_organizer_options
    organizers =
      Announcement.recipients("organizers").includes(:event_organizer).map do |user|
        [[user.event_organizer.name, ("@#{user.handle}" if user.handle)].compact.join(" · "), user.id]
      end
    organizers.sort_by { |label, _| label.downcase }
  end

  # "Top of the site · Notice · Everyone · 26 Dec, 21:30 to 26 Dec, 23:30".
  def announcement_facts(notice)
    return announcement_bell_facts(notice) unless notice.top?

    [t("admin.announcements.places.top"), t("admin.announcements.kinds.#{notice.kind}"),
     notice.recipient_name || t("admin.announcements.audiences.#{notice.audience}"),
     announcement_hours(notice)].join(" · ")
  end

  private

  def announcement_hours(notice)
    ends = [notice.taken_down_at, notice.ends_at].compact.min
    return t("admin.announcements.never_shown") if ends < notice.starts_at

    t("admin.announcements.from_to", from: l(notice.starts_at, format: :short), to: l(ends, format: :short))
  end

  def announcement_bell_facts(notice)
    [t("admin.announcements.places.bell"),
     notice.recipient_name || t("admin.announcements.reached.#{notice.audience}", count: notice.recipients_count.to_i),
     l(notice.created_at, format: :short)].join(" · ")
  end
end
