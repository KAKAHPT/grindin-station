# frozen_string_literal: true

# The signed-in user's own account: profile, password, linked sign-ins and deletion (anonymisation).
class AccountsController < ApplicationController
  before_action :set_user
  # Each new e-mail sends a mail, and each try checks the password; saving the rest of the profile is not counted.
  rate_limit to: 5, within: 10.minutes, only: :update, by: -> { current_user.id }, if: :changes_credentials?,
             with: -> { back_to_account alert: t("flash.alert.try_again_later") }

  def show; end

  def update
    attrs = account_attributes
    if attrs.nil?
      @user.errors.add(:base, :current_password_invalid)
      render :show, status: :unprocessable_content
    elsif @user.update(attrs)
      credentials_saved
      back_to_account(**saved_notice)
    else
      render :show, status: :unprocessable_content
    end
  end

  def unlink_identity
    identity = @user.identities.find(params.expect(:id))
    return back_to_account alert: t("accounts.flash.unlink_refused") unless @user.can_unlink_identity?

    identity.destroy
    Audit.record(:identity_unlinked, subject: identity, provider: identity.provider)
    back_to_account bell_notice: t("accounts.flash.unlinked")
  end

  def destroy
    return back_to_account alert: t("accounts.flash.confirmation_mismatch") unless deletion_confirmed?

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

  def back_to_account(**flash)
    redirect_to account_path(locale: params[:locale]), **flash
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
    return unless @user.saved_change_to_unconfirmed_email? && @user.unconfirmed_email.present?

    ConfirmationsMailer.change(@user).deliver_later
    flash.now[:notice] = t("accounts.flash.email_change_sent", email: @user.unconfirmed_email)
  end

  # A new password or e-mail signs out every other device.
  def end_other_sessions
    @user.sessions.where.not(id: Current.session.id).destroy_all
    @user.end_stream_docks!
    end_other_push_devices(@user)
  end

  def account_params
    params.expect(user: [:name, :email_address, :handle, :country, :pronouns, :bio, :visibility, :show_results,
                         :share_decklists, :feed_scope,
                         :avatar, :judge_public, :judge_available,
                         :banner, :password, :password_confirmation, { player_attributes: [:wizards_email] }])
      .tap { |user| user[:handle] = User.tidy_handle(user[:handle]) if user.key?(:handle) }
  end

  # The user typed the locale's delete word ("delete" / "eliminar").
  def deletion_confirmed?
    params[:confirmation].to_s.strip.casecmp?(t("accounts.show.delete_word"))
  end
end
