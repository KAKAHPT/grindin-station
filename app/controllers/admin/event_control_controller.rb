# frozen_string_literal: true

module Admin
  # /admin/events/:id: one event of any organizer, opened from its name on /admin/events. A site admin corrects a few
  # fields, closes or reopens it, cancels it or puts it back (Events::Control: nothing left behind on
  # the site as litter); everything else stays the organizer's.
  class EventControlController < BaseController
    CORRECTED = %i[name game_format country address start_time end_time date_tba unlisted].freeze
    # What keeps a correction from being saved: an error on one of its fields, or on one they limit.
    CHECKED = [*CORRECTED, :registration_opens_at, :road_ticket_count].freeze

    before_action { @event = Event.find(params.expect(:id)) }

    def show; end

    # The organizer hears of a correction; saving with nothing changed says nothing to anyone. Another setting that
    # is no longer valid (a top cut larger than the field left) does not stand in the way.
    def update
      @event.assign_attributes(corrections)
      return render :show, status: :unprocessable_content unless corrections_valid?

      @event.save!(validate: false)
      changed = @event.saved_changes.slice(*CORRECTED.map(&:to_s))
      tell(changed.transform_values { |from, to| "#{from} → #{to}" }) if changed.any?
      redirect_to admin_event_path(@event), notice: t("admin.events.manage.saved")
    end

    def step
      raise ActionController::RoutingError, "Not Found" unless Events::Control::STEPS.include?(params[:step])

      refused = take(params[:step])
      refresh_pages unless refused
      kind, word = refused ? [:alert, refused] : [:notice, "done.#{params[:step]}"]
      redirect_to admin_event_path(@event), kind => t("admin.events.manage.#{word}")
    end

    private

    # nil when it was done, else the reason's text key.
    def take(step)
      Events::Control.take(@event, step, by: current_user, tell_players: params[:tell_players] == "1")
    end

    # The fields as sent, without those that say what the page showed: a time is shown to the minute, an empty address
    # as an empty box.
    def corrections
      params.expect(event: CORRECTED).reject do |field, value|
        shown = @event.public_send(field)
        shown.respond_to?(:strftime) ? value == shown.strftime("%Y-%m-%dT%H:%M") : value == shown.to_s
      end
    end

    # Keeps only the errors the page can say something about.
    def corrections_valid?
      @event.validate
      (@event.errors.attribute_names - CHECKED).each { |field| @event.errors.delete(field) }
      @event.errors.empty?
    end

    def tell(changes)
      Audit.record("event_corrected", subject: @event, event: @event, **changes.symbolize_keys)
      Notify.create_for([@event.event_organizer.user_id], kind: "event_corrected", subject: @event)
    end

    # The pages open on the event now: a league's, or a tournament's rounds, pairings and standings.
    def refresh_pages
      return Turbo::StreamsChannel.broadcast_refresh_later_to(@event, :tables) if @event.is_a?(League)

      last = @event.rounds.reload.max_by(&:number)
      Live::BroadcastRoundJob.perform_later(last, tables: params[:step] == "reopen") if last
    end
  end
end
