# frozen_string_literal: true

module Admin
  # Admin → Stream Kit: the problems reported from the docks, and who has the kit. Giving it, changing until when and
  # taking it away are here and nowhere else.
  class StreamKitsController < BaseController
    rescue_from(Date::Error) { redirect_to admin_stream_kits_path, alert: t("stream_kit.admin.bad_date") }

    def index # rubocop:disable Metrics/AbcSize
      @reports = StreamKit::Report.includes(:user, :event, kit: { event_organizer: :user })
        .order(Arel.sql("solved_at IS NOT NULL"), created_at: :desc).page(params[:page]).per(20)
      @kits = StreamKit::Kit.includes(:event, event_organizer: :user).order(:created_at).to_a
      @choices =
        EventOrganizer.joins(:user).where(suspended_at: nil, users: { anonymized_at: nil })
          .where.not(id: @kits.map(&:event_organizer_id)).includes(:user).sort_by { |one| one.name.to_s.downcase }
    end

    def create # rubocop:disable Metrics/AbcSize
      organizer = EventOrganizer.find(params.expect(:event_organizer_id))
      kit = StreamKit::Kit.create_or_find_by!(event_organizer: organizer) { |row| row.granted_by = current_user }
      kit.update!(ends_on: ends_on, revoked_at: nil)
      Audit.record("stream_kit_given", subject: kit, organizer: organizer.name, ends_on: ends_on)
      Notify.create_for([organizer.user_id], kind: "stream_kit_given", subject: kit)
      redirect_to admin_stream_kits_path, notice: t("stream_kit.admin.given", name: organizer.name)
    end

    # Until when; or taken away (off) and given back.
    def update # rubocop:disable Metrics/AbcSize
      kit = StreamKit::Kit.find(params.expect(:id))
      kit.update!(params.key?(:off) ? { revoked_at: (Time.current if params[:off] == "true") } : { ends_on: ends_on })
      kit.announce
      Audit.record("stream_kit_changed", subject: kit, organizer: kit.name, ends_on: kit.ends_on,
                                         off: kit.revoked_at.present?)
      redirect_to admin_stream_kits_path, notice: t("stream_kit.admin.changed", name: kit.name)
    end

    def solve
      StreamKit::Report.find(params.expect(:id)).solve!(current_user)
      redirect_to admin_stream_kits_path(page: params[:page]), notice: t("stream_kit.admin.solved_done")
    end

    private

    # Blank: no end.
    def ends_on = params[:ends_on].presence && Date.iso8601(params[:ends_on].to_s)
  end
end
