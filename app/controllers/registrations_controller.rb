# frozen_string_literal: true

class RegistrationsController < ApplicationController
  allow_unauthenticated_access
  layout "auth"
  # By address, and a venue has one for everybody (owner, 2026-12-25).
  rate_limit to: 100, within: 3.minutes, only: :create, with: lambda {
    redirect_to new_registration_url, alert: t("flash.alert.try_again_later")
  }

  def new
    remember_return_to(params[:return_to])
    @user = User.new
  end

  def create
    # The test site sends no mail (lib/staging.rb), so its accounts are confirmed at once.
    @user = User.new(user_params.merge(needs_confirmation: !Staging.on?))

    if @user.save
      Audit.record(:sign_up, actor: @user, subject: @user)
      Staging.on? ? open_at_once : wait_for_confirmation
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  # No session yet: the account opens when the confirmation link in the mail is clicked.
  def wait_for_confirmation
    ConfirmationsMailer.confirm(@user, return_to: session[:return_to_after_authenticating]).deliver_later
    redirect_to new_session_path, notice: t("flash.notice.confirm_email_sent")
  end

  def open_at_once
    start_new_session_for @user
    redirect_to after_authentication_url
  end

  def user_params
    # Organizing is by invitation: the organizer role comes from Admin::OrganizersController#approve, never from here.
    params.expect(user: [:name, :email_address, :password, :password_confirmation])
  end
end
