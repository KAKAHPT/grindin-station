# frozen_string_literal: true

module Admin
  # /admin/organizers (M13 D17): the waiting-list signups (Pending by default, Approved, Declined) with Approve and
  # Decline, then the organizers (OrganizerList), each opening to their request, with one button that takes the access
  # away (suspend) or gives it back (restore). Each list has its own search by name or e-mail.
  class OrganizersController < BaseController
    FILTERS = %w[pending approved declined].freeze

    before_action :set_filters
    before_action :set_signup, only: %i[approve decline]

    def index
      signups = search(WaitlistSignup.public_send(@filter))
      @signups = signups.order(created_at: :desc).page(params[:page]).per(50)
      # One query for every row's account (the e-mails are lower-case on both sides).
      @accounts = User.where(email_address: @signups.map(&:email)).index_by(&:email_address)
      @organizers = OrganizerList.new(show: @show, name: @name, page: params[:organizers_page].to_s)
    end

    def approve
      user = @signup.user
      refused = @signup.with_lock { refusal(user) || (grant(user) && nil) }
      return back_with(alert: refused) if refused

      Notify.create_for([user.id], kind: "organizer_approved", subject: user.event_organizer)
      I18n.with_locale(welcome_language) { OrganizersMailer.approved(user, text: welcome_text).deliver_later }
      back_with(notice: t("admin.organizers.approved_notice", email: @signup.email))
    end

    def decline
      declined = @signup.with_lock { @signup.pending? && @signup.update!(declined_at: Time.current) }
      return back_with(alert: t("admin.organizers.not_pending")) unless declined

      Audit.record("organizer_declined", subject: @signup, email: @signup.email)
      back_with(notice: t("admin.organizers.declined_notice", email: @signup.email))
    end

    # Takes the access away and the events not yet finished off the site; finished ones stay as the players' history.
    # Nothing is deleted: Restore undoes it.
    def suspend
      organizer = EventOrganizer.find(params.expect(:id))
      organizer.update!(suspended_at: Time.current)
      organizer.stream_kit&.changed!
      Audit.record("organizer_suspended", subject: organizer.user, email: organizer.user&.email_address)
      back_with(notice: t("admin.organizers.suspended_notice"))
    end

    def restore
      organizer = EventOrganizer.find(params.expect(:id))
      organizer.update!(suspended_at: nil)
      Audit.record("organizer_restored", subject: organizer.user, email: organizer.user&.email_address)
      back_with(notice: t("admin.organizers.restored_notice"))
    end

    # `to=off` keeps an organizer and all their events off the public site, anything else puts them back
    # (Events::OnSite). They lose nothing of Organizer mode.
    def on_site
      organizer = EventOrganizer.find(params.expect(:id))
      on = params[:to] != "off"
      Events::OnSite.switch(organizer, on: on)
      back_with(notice: t(on ? "admin.on_site.on_saved" : "admin.on_site.off_saved", name: organizer.name))
    end

    private

    # Why the request is not approved, nil when it can be.
    def refusal(user)
      return t("admin.organizers.not_pending") unless @signup.pending?
      return t("admin.organizers.no_account_alert") unless user
      return t("admin.organizers.unconfirmed_alert") unless @signup.approvable?(user)
      return if welcome_text.length <= OrganizersMailer::TEXT_LENGTH

      t("admin.organizers.welcome.too_long", count: OrganizersMailer::TEXT_LENGTH)
    end

    # The e-mail as it was left in the window (a browser sends its lines with CRLF); empty = the usual one.
    def welcome_text = @welcome_text ||= plain(:text).gsub("\r\n", "\n").strip

    def welcome_language = plain(:language).presence_in(I18n.available_locales.map(&:to_s)) || I18n.locale

    # ?text[]=x is dropped, not a 500.
    def plain(key) = params[key].is_a?(String) ? params[key] : ""

    # Someone who already organises keeps their EventOrganizer; whose access was taken away has it back.
    def grant(user)
      restored = user.event_organizer if user.event_organizer&.suspended?
      WaitlistSignup.transaction do
        user.initialize_organizer unless user.event_organizer
        restored&.update!(suspended_at: nil)
        @signup.update!(approved_at: Time.current, approved_by: Current.user)
      end
      Audit.record("organizer_approved", subject: user, email: @signup.email)
      Audit.record("organizer_restored", subject: restored, email: user.email_address) if restored
    end

    # Plain strings only: ?q[]=x is dropped, not a 500; an unknown filter is Pending.
    def set_filters
      filters = params.slice(:filter, :q, :show, :name).permit(:filter, :q, :show, :name)
      @filter = filters[:filter].presence_in(FILTERS) || "pending"
      @q = filters[:q].to_s.strip
      @show = filters[:show].presence_in(OrganizerList::SHOW) || "active"
      @name = filters[:name].to_s.strip
    end

    def set_signup
      @signup = WaitlistSignup.find(params.expect(:id))
    end

    def search(signups)
      return signups if @q.empty?

      pattern = "%#{WaitlistSignup.sanitize_sql_like(@q)}%"
      table = WaitlistSignup.arel_table
      signups.where(table[:name].matches(pattern).or(table[:email].matches(pattern)))
    end

    # The lists with the filters and searches the action was taken from.
    def back_with(message)
      filters = { filter: (@filter unless @filter == "pending"), q: @q.presence,
                  show: (@show unless @show == "active"), name: @name.presence,
                  organizers_page: params[:organizers_page].to_s.presence }.compact
      redirect_to admin_organizers_path(**filters), **message
    end
  end
end
