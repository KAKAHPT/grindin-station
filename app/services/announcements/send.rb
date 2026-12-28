# frozen_string_literal: true

module Announcements
  # Saves an admin's notice and, for the bell, rings everybody it is for. A strip only has to be saved: every page asks
  # for the one to show (SiteNoticeHelper). False, with its errors, when it cannot go.
  class Send
    # A strip's fields travel with the form when the bell is chosen; they mean nothing there.
    STRIP_ONLY = { kind: nil, starts_at: nil, ends_at: nil }.freeze

    def self.call(announcement, by:)
      announcement.assign_attributes(STRIP_ONLY) unless announcement.top?
      announcement.sent_by = by
      Announcement.transaction do
        next false unless announcement.save

        ring(announcement) unless announcement.top?
        Audit.record("announcement_sent", actor: by, place: announcement.place, audience: announcement.audience,
                                          text: announcement.body_en, recipients: announcement.recipients_count,
                                          **{ organizer: announcement.recipient_name }.compact)
        true
      end
    end

    def self.ring(announcement)
      ids = announcement.recipients.ids
      announcement.update!(recipients_count: ids.size)
      Notify.create_for(ids, kind: "announcement", subject: announcement)
    end
    private_class_method :ring
  end
end
