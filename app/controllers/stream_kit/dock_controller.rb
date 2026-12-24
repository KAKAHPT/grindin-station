# frozen_string_literal: true

module StreamKit
  # The dock in OBS (/stream/dock): one page (app/javascript/stream/dock.js) that asks for its state and sends commands.
  # What each person may do is decided here on every request (OpenEvent#role_in): the event's organizers do everything,
  # a Caster runs the stream but does not change the brand.
  class DockController < ApplicationController # rubocop:disable Metrics/ClassLength
    include DockSession

    allow_unauthenticated_access
    layout "stream_kit"
    # The same counts as the site's own sign-in (SessionsController), so the dock is not a second set of tries.
    rate_limit to: 10, within: 10.minutes, only: :sign_in, scope: "sessions", name: "email_and_ip",
               by: -> { [login_email, request.remote_ip].join("|") },
               with: -> { refuse("try_later", :too_many_requests) }
    rate_limit to: 100, within: 1.hour, only: :sign_in, scope: "sessions", name: "email",
               by: -> { login_email }, with: -> { refuse("try_later", :too_many_requests) }
    rate_limit to: 100, within: 3.minutes, only: :sign_in, scope: "sessions", name: "ip",
               with: -> { refuse("try_later", :too_many_requests) }
    rate_limit to: 20, within: 10.minutes, only: :pair, name: "pair", with: lambda {
      refuse("try_later", :too_many_requests)
    }
    rate_limit to: 600, within: 1.minute, only: %i[state act open leave collect], name: "act",
               by: -> { request.remote_ip }, with: -> { refuse("too_fast", :too_many_requests) }
    rate_limit to: 20, within: 10.minutes, only: :continue, name: "continue", with: lambda {
      refuse("try_later", :too_many_requests)
    }
    rate_limit to: 30, within: 10.minutes, only: %i[brand add_sponsor], name: "uploads", with: lambda {
      refuse("try_later", :too_many_requests)
    }
    rate_limit to: 5, within: 10.minutes, only: :report, name: "report", with: lambda {
      refuse("try_later", :too_many_requests)
    }

    before_action :never_kept, except: :show
    before_action :require_dock, only: %i[open leave act brand add_sponsor remove_sponsor report]
    before_action :require_event, only: %i[act report]
    before_action :require_brand, only: :brand
    before_action :require_own_kit, only: %i[add_sponsor remove_sponsor]

    rescue_from Command::Refused, Command::Stale do |error|
      reason = error.is_a?(Command::Stale) ? "stale" : error.message
      render json: { error: reason, state: current_state }, status: :conflict
    end

    def show = nil

    def state = render(json: current_state)

    def sign_in
      user = User.authenticate_by(email_address: login_email, password: params[:password].to_s)
      return enter(user) if user && !user.blocked? && user.confirmed?

      Audit.record(:sign_in_failed, actor: nil, email: login_email) unless user
      refuse(sign_in_problem(user), :unprocessable_content)
    end

    # The browser already has the site open and signed in (the dock's page in a browser tab, not in OBS).
    def continue = current_user ? enter(current_user) : refuse("wrong", :unprocessable_content)

    def sign_out
      close_dock!
      render json: current_state
    end

    # Sign in with the phone (Pairing): a code to show, then "has the phone answered?".
    def pair
      row, code, secret = Pairing.start!(device: Dock.device_name(request.user_agent))
      address = stream_connect_url(code: code)
      render json: { code: Pairing.show(code), secret: secret, ends_at: StreamKit.ms(row.expires_at),
                     short: stream_connect_url.sub(%r{\Ahttps?://}, ""),
                     qr: RQRCode::QRCode.new(address).as_svg(viewbox: true, use_path: true, color: "111315") }
    end

    def collect
      case (answer = Pairing.collect(params[:secret].to_s))
      when :waiting then render json: { waiting: true }
      when :gone then refuse("pair_gone", :gone)
      else enter(answer)
      end
    end

    def open
      kit = OpenEvent.new(dock.user).open!(params[:id].to_s) or return refuse("not_allowed", :forbidden)
      dock.update!(kit: kit)
      render json: current_state
    end

    # Back to the list of events; the stream goes on as it is.
    def leave
      dock.update!(kit: nil)
      render json: current_state
    end

    def act
      Command.call(kit, params[:do], params.to_unsafe_h.except(:controller, :action, :do), by: dock.user)
      render json: current_state
    end

    # for: "event" (this event only) or anything else, all of them: only the kit's own person changes all of them. The
    # very first time there is no event open. "All of them" is also the one being looked at, whatever it had of its own.
    def brand # rubocop:disable Metrics/AbcSize
      values = params.permit(*SaveBrand::PERMITTED)
      row =
        if params[:for] == "event" || !own_kit? then SaveBrand.call(kit: kit, event: kit.event, attributes: values)
        else SaveBrand.everywhere(kit: kit, event: dock.kit&.event, attributes: values)
        end
      return refuse(row.errors.full_messages.to_sentence, :unprocessable_content, said: true) if row.errors.any?

      render json: current_state
    end

    def add_sponsor # rubocop:disable Metrics/AbcSize
      sponsor = kit.sponsors.new(params.permit(:name, :logo).merge(position: kit.sponsors.maximum(:position).to_i + 1))
      return refuse(sponsor.errors.full_messages.to_sentence, :unprocessable_content, said: true) unless sponsor.save

      changed
    end

    def remove_sponsor
      kit.sponsors.find(params.expect(:id)).destroy!
      changed
    end

    def report # rubocop:disable Metrics/AbcSize
      row = Report.new(kit: kit, user: dock.user, event: kit.event, kind: params[:kind].to_s, body: params[:body].to_s,
                       context: ReportContext.for(kit, params[:errors]))
      return refuse("report", :unprocessable_content) unless row.save

      render json: { sent: true }
    end

    private

    # The dock speaks English until another language is picked in it (owner, 2026-12-24): never the site's cookie nor
    # ?locale, which an address saved in OBS would bring back every time.
    def switch_locale
      picked = available_locale(params[:language])
      if picked
        cookies[:gs_dock_language] = { value: picked.to_s, expires: 1.year, path: stream_dock_path, httponly: true,
                                       same_site: :lax }
      end
      I18n.locale = picked || available_locale(cookies[:gs_dock_language]) || I18n.default_locale
      yield
    end

    def current_state
      return DockState.new(dock).to_h if dock

      { phase: "signed_out", site_user: current_user&.display_name }
    end

    def sign_in_problem(user)
      return "wrong" unless user

      user.blocked? ? "blocked" : "unconfirmed"
    end

    def enter(user)
      open_dock!(user)
      render json: current_state
    end

    def changed
      kit.changed!
      render json: current_state
    end

    def kit = @kit ||= dock.kit || OpenEvent.new(dock.user).own_kit

    def role = @role ||= OpenEvent.new(dock.user).role_in(dock.kit)

    def require_event = role || refuse("not_allowed", :forbidden)

    # The organizers of the open event, or the kit's own person while none is (or the one that was is no longer there).
    def require_brand
      return if role == "organizer"

      @kit = OpenEvent.new(dock.user).own_kit
      return refuse("not_allowed", :forbidden) if role || @kit.nil?

      dock.update!(kit: nil)
    end

    # The sponsors are of the whole kit, in every event.
    def require_own_kit
      require_brand
      refuse("not_allowed", :forbidden) unless performed? || own_kit?
    end

    def own_kit? = kit.event_organizer.user_id == dock.user_id

    def refuse(reason, status, said: false)
      render json: said ? { say: reason } : { error: reason }, status: status
    end

    def login_email = params[:email].to_s.strip.downcase.first(User::EMAIL_MAX)

    def never_kept = response.headers["Cache-Control"] = "private, no-store"
  end
end
