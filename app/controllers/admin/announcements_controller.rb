# frozen_string_literal: true

module Admin
  # /admin/announcements: tell everybody, the organizers or the players something, under the bell or in a strip at the
  # top of the site (Announcement), and take a strip down before its end.
  class AnnouncementsController < BaseController
    FIELDS = %i[id place audience recipient_id kind body_en body_pt body_es link starts_at ends_at].freeze

    def index
      now = Time.current.change(sec: 0)
      @announcement = Announcement.new(id: SecureRandom.uuid, place: "top", audience: "everyone", kind: "warn",
                                       starts_at: now, ends_at: now + 2.hours)
      load_sent
    end

    # The form brings the notice's own id, so a second press of the same form sends nothing again.
    def create
      @announcement = Announcement.new(params.expect(announcement: FIELDS))
      return redirect_to(admin_announcements_path) if Announcement.exists?(id: @announcement.id)

      if Announcements::Send.call(@announcement, by: current_user)
        return redirect_to(admin_announcements_path, notice: sent_words)
      end

      load_sent
      render :index, status: :unprocessable_content
    rescue ActiveRecord::RecordNotUnique
      redirect_to admin_announcements_path
    end

    def take_down
      announcement = Announcement.top.find(params.expect(:id))
      if announcement.standing?
        announcement.update!(taken_down_at: Time.current)
        Audit.record("announcement_taken_down", text: announcement.body_en)
      end
      redirect_to admin_announcements_path, notice: t("admin.announcements.taken_down_notice")
    end

    private

    def load_sent
      @sent = Announcement.includes(recipient: :event_organizer).order(created_at: :desc).page(params[:page]).per(20)
    end

    def sent_words
      return t("admin.announcements.sent_bell", count: @announcement.recipients_count) unless @announcement.top?
      return t("admin.announcements.sent_top") unless @announcement.starts_at.future?

      t("admin.announcements.sent_later", time: l(@announcement.starts_at, format: :short))
    end
  end
end
