# frozen_string_literal: true

# The signed-in user's own account: a menu with one page per subject (?section=), profile, visibility, linked accounts,
# password, phone notices, team, judge and deletion (anonymisation). A save comes back to the page it was made on.
class AccountsController < ApplicationController
  before_action :set_user
  helper_method :account_sections, :account_section
  # Each new e-mail sends a mail, and each try checks the password; saving the rest of the profile is not counted.
  rate_limit to: 5, within: 10.minutes, only: :update, by: -> { current_user.id }, if: :changes_credentials?,
             with: -> { back_to_account account_section, alert: t("flash.alert.try_again_later") }

  def show; end

  def update
    attrs = account_attributes
    return refuse_password if attrs.nil?
    return refuse unless @user.update(attrs)

    credentials_saved
    back_to_account(account_section, **saved_notice)
  end

  def unlink_identity
    identity = @user.identities.find(params.expect(:id))
    return back_to_account "links", alert: t("accounts.flash.unlink_refused") unless @user.can_unlink_identity?

    identity.destroy
    Audit.record(:identity_unlinked, subject: identity, provider: identity.provider)
    back_to_account "links", bell_notice: t("accounts.flash.unlinked")
  end

  def destroy
    return back_to_account "delete", alert: t("accounts.flash.confirmation_mismatch") unless deletion_confirmed?

    Audit.record(:account_deleted, subject: @user)
    Accounts::Anonymize.call(user: @user)
    terminate_session
    redirect_to root_path(locale: params[:locale]), notice: t("accounts.flash.deleted")
  end

  private

  def set_user
    @user = current_user
  end

  # A pending e-mail change says what to do next; a plain save only that it was saved.
  def saved_notice
    flash[:notice] ? { notice: flash[:notice] } : { bell_notice: t("accounts.flash.updated") }
  end

  # The pages this account has now, in the menu's order.
  def account_sections
    @account_sections ||= ["profile", "visibility", "links", "password", ("phone" if Push.configured?),
                           ("team" if Features.on?(:teams)), ("judge" if Features.on?(:judges)), "delete"].compact
  end

  def account_section = account_sections.find { |section| section == params[:section] } || "profile"

  def back_to_account(section, **flash)
    redirect_to account_path(locale: params[:locale], section: (section unless section == "profile")), **flash
  end

  # The page is drawn again with what was typed (never the files nor the passwords). A new e-mail is not on the user
  # until its link is opened, so the page gets it apart.
  def refuse
    @typed_email = account_params[:email_address] if email_changes?(account_params.to_h)
    render :show, status: :unprocessable_content
  end

  def refuse_password
    @user.assign_attributes(account_params.except(:avatar, :banner, :password, :password_confirmation, :email_address))
    @user.errors.add(:base, :current_password_invalid)
    refuse
  end

  # Permitted attributes; blank password fields keep the password. Nil when a user who chose a password
  # changes it or the e-mail without the right current one (OAuth-created users have none to give).
  def account_attributes
    attrs = account_params.to_h
    attrs = attrs.except("password", "password_confirmation") if attrs["password"].blank?
    return if current_password_needed?(attrs) && !@user.authenticate(params.dig(:user, :current_password).to_s)

    attrs = pend_email_change(attrs)
    attrs["password"].present? ? attrs.merge("password_set" => true) : attrs
  end

  # A new e-mail is not applied here: it waits in unconfirmed_email for the link sent to that address.
  def pend_email_change(attrs)
    return attrs unless email_changes?(attrs)

    # Asked for in this save, even when it is the address already waiting: the link is sent again.
    @user.unconfirmed_email_will_change!
    attrs.except("email_address").merge("unconfirmed_email" => User.normalize_value_for(:email_address,
                                                                                        attrs["email_address"].to_s))
  end

  def email_changes?(attrs)
    attrs.key?("email_address") &&
      User.normalize_value_for(:email_address, attrs["email_address"].to_s) != @user.email_address
  end

  def changes_credentials?
    attrs = account_params
    attrs["password"].present? || email_changes?(attrs)
  end

  def current_password_needed?(attrs)
    @user.password_set && (attrs["password"].present? || email_changes?(attrs))
  end

  def credentials_saved
    end_other_sessions if @user.saved_change_to_password_digest?
    Audit.record(:password_changed, subject: @user) if @user.saved_change_to_password_digest?
    return unless @user.saved_change_to_unconfirmed_email?
    return email_change_cancelled if @user.unconfirmed_email.blank?

    ConfirmationsMailer.change(@user).deliver_later
    flash.now[:notice] = t("accounts.flash.email_change_sent", email: @user.unconfirmed_email)
  end

  # A new password takes a waiting e-mail change with it (User), so its link no longer works.
  def email_change_cancelled
    flash.now[:notice] = t("accounts.flash.email_change_cancelled", email: @user.unconfirmed_email_before_last_save)
  end

  # A new password or e-mail signs out every other device.
  def end_other_sessions
    @user.sessions.where.not(id: Current.session.id).destroy_all
    @user.end_stream_docks!
    end_other_push_devices(@user)
  end

  def account_params
    params.expect(user: [:name, :email_address, :handle, :country, :pronouns, :bio, :visibility, :show_results,
                         :share_decklists, :organizer_messages, :feed_scope, :show_team, :avatar, :banner,
                         :judge_public, :judge_first, :judge_available, :password, :password_confirmation,
                         { player_attributes: [:wizards_email], links: ProfileLinks::NETWORKS.keys }])
      .tap { |user| user[:handle] = User.tidy_handle(user[:handle]) if user.key?(:handle) }
  end

  # The user typed the locale's delete word ("delete" / "eliminar").
  def deletion_confirmed?
    params[:confirmation].to_s.strip.casecmp?(t("accounts.show.delete_word"))
  end
end
