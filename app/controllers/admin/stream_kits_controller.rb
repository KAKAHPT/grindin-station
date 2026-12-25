# frozen_string_literal: true

module Admin
  # Admin → Stream Kit: who asks for the kit, the problems reported from the docks, and who has it. Giving it,
  # changing until when and taking it away are here and nowhere else.
  class StreamKitsController < BaseController
    rescue_from(Date::Error) { redirect_to admin_stream_kits_path, alert: t("stream_kit.admin.bad_date") }

    def index # rubocop:disable Metrics/AbcSize
      @requests = StreamKit::Request.waiting.includes(:user).to_a
      @reports = StreamKit::Report.includes(:user, :event, kit: { event_organizer: :user })
        .order(Arel.sql("solved_at IS NOT NULL"), created_at: :desc).page(params[:page]).per(20)
      @kits = StreamKit::Kit.includes(:event, event_organizer: :user).order(:created_at).to_a
      @choices =
        EventOrganizer.joins(:user).where(suspended_at: nil, users: { anonymized_at: nil })
          .where.not(id: @kits.map(&:event_organizer_id)).includes(:user).sort_by { |one| one.name.to_s.downcase }
    end

    # An organizer who has it already (a page left open, two admins) keeps the last day it has.
    def create # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
      organizer = EventOrganizer.find(params.expect(:event_organizer_id))
      last_day = ends_on
      raise Date::Error if last_day&.past?

      kit = StreamKit::Kit.create_or_find_by!(event_organizer: organizer) { |row| row.revoked_at = Time.current }
      kit.with_lock do
        next if kit.active?

        kit.update!(ends_on: last_day, revoked_at: nil, granted_by: current_user)
        Audit.record("stream_kit_given", subject: kit, organizer: organizer.name, ends_on: last_day)
        tell_given(kit)
      end
      redirect_to admin_stream_kits_path, notice: t("stream_kit.admin.given", name: organizer.name)
    end

    # Until when; or taken away (off) and given back.
    def update # rubocop:disable Metrics/AbcSize
      kit = StreamKit::Kit.find(params.expect(:id))
      had_it = kit.active?
      kit.update!(params.key?(:off) ? { revoked_at: (Time.current if params[:off] == "true") } : { ends_on: ends_on })
      kit.announce
      Audit.record("stream_kit_changed", subject: kit, organizer: kit.name, ends_on: kit.ends_on,
                                         off: kit.revoked_at.present?)
      tell_given(kit) unless had_it
      redirect_to admin_stream_kits_path, notice: t("stream_kit.admin.changed", name: kit.name)
    end

    # A request answered with "not now".
    def decline
      organizer = EventOrganizer.find(params.expect(:id))
      declined = StreamKit::Request.new(organizer).decline!
      redirect_to admin_stream_kits_path,
                  notice: (t("stream_kit.admin.declined", name: organizer.name) if declined)
    end

    def solve
      StreamKit::Report.find(params.expect(:id)).solve!(current_user)
      redirect_to admin_stream_kits_path(page: params[:page]), notice: t("stream_kit.admin.solved_done")
    end

    private

    # The organizer hears it under the bell, with the last day when there is one; a request of theirs is answered.
    def tell_given(kit)
      return unless kit.active?

      StreamKit::Request.new(kit.event_organizer).close!
      return unless Features.on?(:stream_kit_open) # the page still says it comes soon

      Notify.create_for([kit.event_organizer.user_id], kind: "stream_kit_given", subject: kit)
    end

    # Blank: no end.
    def ends_on = params[:ends_on].presence && Date.iso8601(params[:ends_on].to_s)
  end
end
