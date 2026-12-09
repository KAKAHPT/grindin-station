# frozen_string_literal: true

# The Judge badge was approved (Judges::Approve).
class JudgesMailer < ApplicationMailer
  def approved(user)
    @user = user
    mail subject: t("judges_mailer.approved.subject"), to: user.email_address
  end
end
