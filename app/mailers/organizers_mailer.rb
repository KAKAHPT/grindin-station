# frozen_string_literal: true

# Sent when an admin approves a waiting-list signup (M13 D17): the text left in the window that approves
# (admin/organizers/_approve), or the usual one, and the button to the organizer area. An answer goes to the contact.
class OrganizersMailer < ApplicationMailer
  TEXT_LENGTH = 2000

  # The usual text, in the current language.
  def self.approved_text(user)
    [I18n.t("organizers_mailer.approved.greeting", name: user.name),
     I18n.t("organizers_mailer.approved.body")].join("\n\n")
  end

  def approved(user, text: nil)
    @text = text.presence || self.class.approved_text(user)
    mail subject: t("organizers_mailer.approved.subject"), to: user.email_address, reply_to: CONTACT
  end
end
