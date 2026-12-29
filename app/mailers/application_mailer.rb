# frozen_string_literal: true

class ApplicationMailer < ActionMailer::Base
  self.delivery_job = MailDeliveryJob

  # The logo's address carries a version taken from the file: the mail services keep a picture by its address.
  LOGO_VERSION = Digest::SHA256.file(Rails.public_path.join("logo-mail.png")).hexdigest.first(8)

  # Who reads the answers, for a mail that asks for one (the sender takes none).
  CONTACT = "contact@grindinstation.gg"

  # The sender: MAIL_FROM, else noreply at the site's domain.
  default from: lambda {
    ENV["MAIL_FROM"].presence || "#{I18n.t('app.name')} <noreply@#{ENV.fetch('GS_DOMAIN', 'grindin.test')}>"
  }
  layout "mailer"
end
