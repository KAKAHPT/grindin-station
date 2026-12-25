# frozen_string_literal: true

class ConfirmationsMailer < ApplicationMailer
  # return_to: the page the sign-up started from (Authentication#remember_return_to checks it again when it comes back).
  def confirm(user, return_to: nil)
    @user = user
    @url = confirmation_url(user.generate_token_for(:email_confirmation), locale: I18n.locale, return_to: return_to)
    mail subject: t("confirmations_mailer.confirm.subject"), to: user.email_address
  end

  # To the new address of a pending e-mail change.
  def change(user)
    @user = user
    mail subject: t("confirmations_mailer.change.subject"), to: user.unconfirmed_email
  end
end
