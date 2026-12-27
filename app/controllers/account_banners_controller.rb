# frozen_string_literal: true

# Save banner, in the account's Adjust banner window (owner, 2026-12-27): the banner and its place on the profile,
# nothing else. The page changes in place, so what is typed in the rest of the account stays typed.
class AccountBannersController < ApplicationController
  def update
    @user = current_user
    return refuse(t("accounts.banner.choose")) unless chosen || @user.banner.attached?
    return refuse(@user.errors.full_messages.to_sentence) unless @user.save_banner(file: chosen, place: place)

    saved
  end

  private

  def chosen
    params[:banner] if params[:banner].is_a?(ActionDispatch::Http::UploadedFile)
  end

  def place = BannerPosition.read(params[:place].to_s)

  def saved
    text = t("accounts.banner.saved")
    respond_to do |format|
      format.turbo_stream { render turbo_stream: saved_streams(text) }
      format.html { redirect_to account_path(locale: params[:locale]), bell_notice: text }
    end
  end

  def saved_streams(text)
    [turbo_stream.replace("account_banner", partial: "accounts/banner", locals: { user: @user }),
     turbo_stream.replace("banner_adjust", partial: "accounts/banner_adjust", locals: { user: @user }),
     turbo_stream.remove_all("#notices [data-flash]"),
     turbo_stream.append("notices", partial: "shared/notices", locals: { messages: { bell_notice: text } })]
  end

  def refuse(text)
    respond_to do |format|
      format.turbo_stream do
        render status: :unprocessable_content, turbo_stream: turbo_stream.update("banner_adjust_error", plain: text)
      end
      format.html { redirect_to account_path(locale: params[:locale]), alert: text }
    end
  end
end
