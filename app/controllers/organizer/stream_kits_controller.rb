# frozen_string_literal: true

module Organizer
  # Organizer mode → Stream Kit: put the kit in OBS (the scene file, the dock's address), the organizer's brand on the
  # stream, and the docks signed in. Only the kit's own person; an event's Organizers and Casters use the dock.
  class StreamKitsController < OrganizerController
    require_organizer
    layout "application"
    before_action :not_out_yet, unless: -> { Features.on?(:stream_kit_open) }
    before_action :find_kit
    # The page's own pictures of the stream, in frames.
    content_security_policy(only: :preview) { |policy| policy.frame_ancestors :self }
    rate_limit to: 30, within: 10.minutes, only: %i[update create_sponsor], name: "uploads",
               with: -> { redirect_to organizer_stream_kit_path, alert: t("flash.alert.try_again_later") }

    # Without a kit the page is where to ask for one.
    def show
      return without_kit unless @kit

      @event = chosen_event
      @brand = (@event ? @kit.brands.find_or_initialize_by(event: @event) : @kit.main_brand)
      load_page
    end

    def ask
      sent = StreamKit::Request.new(current_organizer).ask!
      redirect_to organizer_stream_kit_path, notice: (t("stream_kit.site.ask.done") if sent)
    end

    def update
      @event = chosen_event
      @brand = StreamKit::SaveBrand.call(kit: @kit, event: @event, remove: Array(params[:remove]),
                                         attributes: params.fetch(:brand, {}).permit(*StreamKit::SaveBrand::PERMITTED))
      return redirect_to(here, notice: t("stream_kit.site.saved")) if @brand.errors.empty?

      load_page
      render :show, status: :unprocessable_content
    end

    def create_sponsor
      sponsor = @kit.sponsors.new(params.expect(sponsor: %i[name logo]))
      sponsor.position = @kit.sponsors.maximum(:position).to_i + 1
      return redirect_to(here, alert: sponsor.errors.full_messages.to_sentence) unless sponsor.save

      changed!
    end

    def destroy_sponsor
      @kit.sponsors.find(params.expect(:id)).destroy!
      changed!
    end

    # The scene collection for OBS, with this kit's link inside.
    def scenes
      system = params.expect(:system).presence_in(StreamKit::SceneFile::SYSTEMS) || raise(ActiveRecord::RecordNotFound)
      file = StreamKit::SceneFile.new(@kit, system: system, live_url: address_in_obs(stream_live_url),
                                            caster_url: lambda { |number|
                                              "#{address_in_obs(stream_live_caster_url)}&n=#{number}"
                                            })
      response.headers["Cache-Control"] = "private, no-store"
      send_data file.to_json, filename: "Grindin Station (#{system}).json", type: "application/json"
    end

    # The link inside OBS stops working at once: for a file that ended up with somebody else.
    def new_link
      @kit.new_link!
      @kit.announce
      Audit.record("stream_kit_new_link", subject: @kit)
      redirect_to here, notice: t("stream_kit.site.new_link_done")
    end

    def disconnect
      docks.find(params.expect(:id)).destroy!
      redirect_to here, notice: t("stream_kit.site.disconnected")
    end

    def preview
      raise ActiveRecord::RecordNotFound unless StreamKit::Preview::SCREENS.key?(params[:screen])

      @preview = StreamKit::Preview.state(@kit, chosen_event, params[:screen])
      render "stream_kit/live/show", layout: "stream_kit"
    end

    private

    # Until the kit is out (owner, 2026-12-25) everybody reads that it comes soon, whoever was given one too.
    def not_out_yet
      action_name == "show" ? without_kit : raise(ActiveRecord::RecordNotFound)
    end

    def without_kit = render(:none, locals: { kit_request: StreamKit::Request.new(current_organizer) })

    def find_kit
      @kit = StreamKit::Kit.active.find_by(event_organizer: current_organizer)
      raise ActiveRecord::RecordNotFound if @kit.nil? && %w[show ask].exclude?(action_name)
    end

    # A page of OBS with this kit's key, after the # so that it never reaches a log.
    def address_in_obs(url) = "#{Staging.stream_address(url)}#t=#{@kit.overlay_token}"

    # ?event=: the look of one event only; anything else: all events.
    def chosen_event = events.find { |event| event.id == params[:event] }

    def events
      @events ||= Tournament.where(event_organizer: current_organizer, format: "multiplayer").not_over
        .where.not(state: :canceled).order(:start_time).limit(30).to_a
    end

    # Every dock of this person, and those other people opened on this kit.
    def docks = StreamKit::Dock.where(user: current_user).or(StreamKit::Dock.where(kit: @kit))

    def load_page
      events
      @look = @kit.brand_for(@event)
      @sponsors = @kit.sponsors.with_attached_logo.to_a
      recent = docks.where(last_seen_at: StreamKit::Dock::LIFETIME.ago..)
      @docks = recent.includes(:user).order(last_seen_at: :desc).to_a
    end

    def changed!
      @kit.changed!
      redirect_to here, notice: t("stream_kit.site.saved")
    end

    def here = organizer_stream_kit_path(event: chosen_event&.id)
  end
end
