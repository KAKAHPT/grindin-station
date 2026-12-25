# frozen_string_literal: true

module Admin
  # /admin/organizers (M13 D17): the waiting-list signups (Pending by default, Approved, Declined) with Approve and
  # Decline, then the current organizers with Revoke (no events) and Suspend / Restore. The search box narrows
  # both lists by name or e-mail.
  class OrganizersController < BaseController
    FILTERS = %w[pending approved declined].freeze

    before_action :set_filters
    before_action :set_signup, only: %i[approve decline]

    def index
      signups = search(WaitlistSignup.public_send(@filter), WaitlistSignup.arel_table[:name],
                       WaitlistSignup.arel_table[:email])
      @signups = signups.order(created_at: :desc).page(params[:page]).per(50)
      # One query for every row's account (the e-mails are lower-case on both sides).
      @accounts = User.where(email_address: @signups.map(&:email)).index_by(&:email_address)
      load_organizers
    end

    def approve
      user = @signup.user
      return back_with(alert: t("admin.organizers.not_pending")) unless @signup.pending?
      return back_with(alert: t("admin.organizers.no_account_alert")) unless user
      return back_with(alert: t("admin.organizers.unconfirmed_alert")) unless @signup.approvable?(user)

      grant(user)
      OrganizersMailer.approved(user).deliver_later
      back_with(notice: t("admin.organizers.approved_notice", email: @signup.email))
    end

    def decline
      return back_with(alert: t("admin.organizers.not_pending")) unless @signup.pending?

      @signup.update!(declined_at: Time.current)
      Audit.record("organizer_declined", subject: @signup, email: @signup.email)
      back_with(notice: t("admin.organizers.declined_notice", email: @signup.email))
    end

    # Only an organizer with no events, no circuits and nothing organized (or asked) together with another: destroying
    # one would destroy them too, and leave the person on that event's Staff.
    def revoke
      # Logo and banner loaded with it: destroying purges both.
      organizer = EventOrganizer.with_attached_logo.with_attached_banner.find(params.expect(:id))
      refusal = revoke_refusal(organizer)
      return back_with(alert: t("admin.organizers.#{refusal}")) if refusal

      organizer.destroy!
      decline_signup_of(organizer.user)
      back_with(notice: t("admin.organizers.revoked_notice"))
    end

    # An organizer with events cannot be revoked (that would delete them): suspending takes the access away and
    # hides the events not yet finished; finished ones stay as the players' history. Restore undoes it.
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

    # Why an organizer cannot be revoked (the key of the message), or nil.
    def revoke_refusal(organizer)
      return "revoke_refused" if organizer.events.exists? || organizer.circuits.exists?
      return "revoke_refused_together" if organizer.event_collaborations.live.exists?

      "revoke_refused_euro" if organizer.euro_roles.active.exists? || ::Euro::Role.active.exists?(user: organizer.user)
    end

    # Audits the revocation; the waiting-list signup, if any, leaves Approved (the list shows who can organize today).
    def decline_signup_of(user)
      Audit.record("organizer_revoked", subject: user, email: user&.email_address)
      return unless user

      WaitlistSignup.approved.where(email: user.email_address.to_s.downcase)
        .update_all(approved_at: nil, declined_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    end

    def load_organizers
      organizers = search(EventOrganizer.joins(:user).includes(:user), User.arel_table[:name],
                          User.arel_table[:email_address])
      @organizers = organizers.order(created_at: :desc).page(params[:organizers_page]).per(50)
      @events_counts, @circuits_counts, @together_counts = counts_for(@organizers.map(&:id))
    end

    def counts_for(ids)
      # The events they created, their circuits, and the events they organize (or are asked to) with another.
      [Event, Circuit, EventCollaboration.live].map do |rows|
        rows.where(event_organizer_id: ids).group(:event_organizer_id).count
      end
    end

    # Someone who already organises keeps their EventOrganizer.
    def grant(user)
      WaitlistSignup.transaction do
        user.initialize_organizer unless user.event_organizer
        @signup.update!(approved_at: Time.current, approved_by: Current.user)
      end
      Audit.record("organizer_approved", subject: user, email: @signup.email)
    end

    # Plain strings only: ?q[]=x is dropped, not a 500; an unknown filter is Pending.
    def set_filters
      filters = params.slice(:filter, :q).permit(:filter, :q)
      @filter = filters[:filter].presence_in(FILTERS) || "pending"
      @q = filters[:q].to_s.strip
    end

    def set_signup
      @signup = WaitlistSignup.find(params.expect(:id))
    end

    # name and email are Arel attributes (the signups' own columns, or the joined users' for organizers).
    def search(scope, name, email)
      return scope if @q.empty?

      pattern = "%#{WaitlistSignup.sanitize_sql_like(@q)}%"
      scope.where(name.matches(pattern).or(email.matches(pattern)))
    end

    # The list with the filter and search the action was taken from.
    def back_with(message)
      filters = { filter: (@filter unless @filter == "pending"), q: @q.presence,
                  organizers_page: params[:organizers_page].to_s.presence }.compact
      redirect_to admin_organizers_path(**filters), **message
    end
  end
end
